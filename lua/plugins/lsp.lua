-- Roslyn hover docs come with CommonMark escapes and HTML entities (v1\.0, &lt;); clean them before display
local entities = { nbsp = " ", lt = "<", gt = ">", amp = "&", quot = '"', apos = "'" }
local function roslyn_hover()
    local bufnr = vim.api.nvim_get_current_buf()
    local client = vim.lsp.get_clients({ bufnr = bufnr, name = "roslyn" })[1]
    if not client then return vim.lsp.buf.hover() end
    local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
    client:request("textDocument/hover", params, function(_, result)
        if not (result and result.contents) then return end
        local c = result.contents
        local val = type(c) == "table" and c.value or c
        if type(val) == "string" then
            val = val:gsub("\\(%p)", "%1"):gsub("&(%a+);", function(e) return entities[e] end)
            if type(c) == "table" then c.value = val else result.contents = val end
        end
        local lines = vim.lsp.util.convert_input_to_markdown_lines(result.contents)
        if vim.tbl_isempty(lines) then return end
        vim.lsp.util.open_floating_preview(lines, "markdown", { focus_id = "textDocument/hover" })
    end, bufnr)
end

-- Deduplicate diagnostics (Roslyn sends same diagnostic per project context)
local orig_diagnostic_handler = vim.lsp.handlers["textDocument/publishDiagnostics"]
vim.lsp.handlers["textDocument/publishDiagnostics"] = function(err, result, ctx, config)
    local client = vim.lsp.get_client_by_id(ctx.client_id)
    if client and client.name == "roslyn" and result and result.diagnostics then
        local seen, deduped = {}, {}
        for _, d in ipairs(result.diagnostics) do
            local key = d.range.start.line .. ":" .. d.range.start.character .. ":" .. d.message
            if not seen[key] then
                seen[key] = true
                table.insert(deduped, d)
            end
        end
        result.diagnostics = deduped
    end
    orig_diagnostic_handler(err, result, ctx, config)
end

-- One set of LSP keymaps for every server (roslyn included)
vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("LspKeymaps", { clear = true }),
    callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if client and client.name == "copilot" then return end -- attaches everywhere; not a code server
        local sp = require("snacks").picker
        local function map(lhs, rhs, desc)
            vim.keymap.set("n", lhs, rhs, { buffer = args.buf, desc = desc })
        end
        map("K", roslyn_hover, "Hover docs") -- plain hover unless roslyn is attached
        map("gd", sp.lsp_definitions, "Go to definition")
        map("gD", vim.lsp.buf.declaration, "Go to declaration")
        map("gr", sp.lsp_references, "Find references")
        map("gi", sp.lsp_implementations, "Go to implementation")
        map("gy", sp.lsp_type_definitions, "Go to type definition")
        map("<leader>rn", vim.lsp.buf.rename, "Rename symbol")
        map("<leader>ca", vim.lsp.buf.code_action, "Code action")
        map("<leader>ls", sp.lsp_symbols, "Document symbols")
        map("<leader>lw", sp.lsp_workspace_symbols, "Workspace symbols")
        map("<leader>li", "<cmd>LspInfo<CR>", "LSP info")
    end,
})

return {
    {
        "williamboman/mason.nvim",
        cmd = { "Mason", "MasonInstall", "MasonUpdate", "MasonUninstall", "MasonLog" },
        event = { "BufReadPre", "BufNewFile" },
        config = function()
            require("mason").setup({
                registries = {
                    "github:mason-org/mason-registry",
                    "github:Crashdummyy/mason-registry",
                },
            })
        end,
    },
    {
        -- Bridges Mason and lspconfig: ensures servers are installed before they start
        "williamboman/mason-lspconfig.nvim",
        event = { "BufReadPre", "BufNewFile" },
        dependencies = { "williamboman/mason.nvim" },
        config = function()
            require("mason-lspconfig").setup({
                -- These will be auto-installed by Mason on first launch if missing
                ensure_installed = {
                    "lua_ls",   -- Lua
                    "clangd",   -- C / C++
                    "ts_ls",    -- JS / TS / React
                },
                -- CRITICAL: do NOT auto-enable every installed server. Otherwise
                -- mason-lspconfig calls vim.lsp.enable() on ALL installed servers
                -- (omnisharp, vtsls, eslint, fsautocomplete...), so C# files get
                -- BOTH omnisharp AND roslyn attaching (double-indexing = PC lag),
                -- and TS files get ts_ls + vtsls + eslint at once. We enable the
                -- servers we actually want explicitly below (and roslyn.nvim owns
                -- C#), so keep this off.
                automatic_enable = false,
            })
        end,
    },
    {
        "neovim/nvim-lspconfig",
        event = { "BufReadPre", "BufNewFile" },
        dependencies = {
            "williamboman/mason-lspconfig.nvim",
            "saghen/blink.cmp",
            "folke/snacks.nvim",
        },
        config = function()
            local capabilities = require("blink.cmp").get_lsp_capabilities(
                vim.lsp.protocol.make_client_capabilities()
            )

            -- Lua (cmd, filetypes, root markers come from nvim-lspconfig's lsp/lua_ls.lua)
            vim.lsp.config("lua_ls", {
                capabilities = capabilities,
                settings = {
                    Lua = {
                        runtime = { version = "LuaJIT" },
                        -- lazydev.nvim handles workspace library — don't set it here
                        workspace = { checkThirdParty = false },
                        telemetry = { enable = false },
                    },
                },
            })

            -- C / C++
            -- For project-wide references (gr), clangd needs a compile_commands.json.
            -- Generate it with: cmake -DCMAKE_EXPORT_COMPILE_COMMANDS=ON -B build
            -- or bear: bear -- make
            vim.lsp.config.clangd = {
                cmd = {
                    "clangd",
                    -- clangd writes its message trace to stderr, and Neovim
                    -- logs all LSP stderr at ERROR level -- 20k lines and ~7MB
                    -- of lsp.log per session, one synchronous write per RPC
                    -- message. Errors only.
                    "--log=error",
                    "--offset-encoding=utf-16",
                    "--background-index",          -- index whole project for cross-file gr/gd
                    "--background-index-priority=normal", -- default throttles indexing to idle
                                                          -- priority, which crawls on big trees
                    "--pch-storage=memory",        -- preambles are ~18MB each in Blender-sized
                                                   -- headers; RAM beats round-tripping to disk
                    "-j=12",                       -- indexer threads (of 16 cores), leaves headroom
                    "--clang-tidy",                -- live clang-tidy diagnostics
                    "--header-insertion=iwyu",     -- suggest correct headers (include-what-you-use)
                    "--completion-style=detailed", -- show full function signatures in completion
                    "--function-arg-placeholders=false",
                },
                root_markers = { ".clangd", "compile_commands.json", ".git" },
                capabilities = capabilities,
                -- Full-document sync: avoids a Neovim incremental-sync core bug
                -- (vim/lsp/sync.lua:136 assertion in compute_diff with clangd).
                flags = { allow_incremental_sync = false },
            }

            -- JS / TS / React (lspconfig's ts_ls prefers the project's own node_modules server)
            vim.lsp.config("ts_ls", { capabilities = capabilities })

            vim.lsp.enable({ "lua_ls", "clangd", "ts_ls" })
            -- Roslyn handles C# — prevent OmniSharp from auto-starting
            vim.lsp.enable("omnisharp", false)
        end,
    },
}
