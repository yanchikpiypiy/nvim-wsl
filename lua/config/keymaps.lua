local map = vim.keymap.set
local opts = { silent = true }

map("n", "<Esc>", "<Cmd>noh<CR>", { silent = true })

-- Drop Neovim's gr* LSP defaults so `gr` (references) fires without waiting
for _, k in ipairs({ "grn", "gra", "grr", "gri", "grt", "grx" }) do
    pcall(vim.keymap.del, { "n", "x" }, k)
end

-- ===============================
-- Diagnostics
-- ===============================
map("n", "<leader>d", vim.diagnostic.open_float, vim.tbl_extend("force", opts, { desc = "Show Diagnostics" }))

map("n", "<leader>vs", "<cmd>luafile %<CR>", vim.tbl_extend("force", opts, { desc = "Reload current config file" }))

-- Notifications (snacks notifier)
map("n", "<leader>un", function() require("snacks").notifier.show_history() end, vim.tbl_extend("force", opts, { desc = "Notification history" }))
map("n", "<leader>ud", function() require("snacks").notifier.hide() end,          vim.tbl_extend("force", opts, { desc = "Dismiss notifications" }))

-- Inlay hints toggle
map("n", "<leader>lh", function()
    local enabled = vim.lsp.inlay_hint.is_enabled({ bufnr = 0 })
    vim.lsp.inlay_hint.enable(not enabled, { bufnr = 0 })
    vim.notify(enabled and "Inlay hints off" or "Inlay hints on", vim.log.levels.INFO)
end, vim.tbl_extend("force", opts, { desc = "Toggle inlay hints" }))

-- Theme picker (live preview while hovering; Esc restores)
map("n", "<leader>ut", function() require("config.theme").pick() end,
    vim.tbl_extend("force", opts, { desc = "Pick theme" }))

-- Palette tuner: pick a symbol kind, hover swatches, <CR> saves into palette.lua
map("n", "<leader>up", function() require("config.palette_tuner").pick() end,
    vim.tbl_extend("force", opts, { desc = "Tune palette colour" }))

-- Window resizing
map("n", "<C-Left>",  "<cmd>vertical resize -2<CR>",  vim.tbl_extend("force", opts, { desc = "Decrease width" }))
map("n", "<C-Right>", "<cmd>vertical resize +2<CR>",  vim.tbl_extend("force", opts, { desc = "Increase width" }))
map("n", "<C-Up>",    "<cmd>resize +2<CR>",            vim.tbl_extend("force", opts, { desc = "Increase height" }))
map("n", "<C-Down>",  "<cmd>resize -2<CR>",            vim.tbl_extend("force", opts, { desc = "Decrease height" }))

-- Window jumping
map("n", "<A-Left>",  "<C-w>h", vim.tbl_extend("force", opts, { desc = "Window left" }))
map("n", "<A-Right>", "<C-w>l", vim.tbl_extend("force", opts, { desc = "Window right" }))
map("n", "<A-Up>",    "<C-w>k", vim.tbl_extend("force", opts, { desc = "Window up" }))
map("n", "<A-Down>",  "<C-w>j", vim.tbl_extend("force", opts, { desc = "Window down" }))

-- Closing: split (never quits nvim), other splits, file (keeps layout)
map("n", "<leader>q",  "<C-w>c", vim.tbl_extend("force", opts, { desc = "Close split" }))
map("n", "<leader>o",  "<C-w>o", vim.tbl_extend("force", opts, { desc = "Close other splits" }))
map("n", "<leader>bd", function() Snacks.bufdelete() end, vim.tbl_extend("force", opts, { desc = "Close file, keep layout" }))

-- Line editing (mostly ThePrimeagen's remaps)
map("n", "<leader>sl", "i<CR><Esc>", vim.tbl_extend("force", opts, { desc = "Split line at cursor" }))
map("v", "J", ":m '>+1<CR>gv=gv", vim.tbl_extend("force", opts, { desc = "Move selection down" }))
map("v", "K", ":m '<-2<CR>gv=gv", vim.tbl_extend("force", opts, { desc = "Move selection up" }))
map("n", "J", "mzJ`z", vim.tbl_extend("force", opts, { desc = "Join lines, keep cursor" }))
map("n", "<leader>rw", [[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]], { desc = "Replace word in file" })
map("n", "Q", "<nop>", opts)

-- Keep the cursor centered when scrolling / jumping between search matches
map("n", "<C-d>", "<C-d>zz", opts)
map("n", "<C-u>", "<C-u>zz", opts)
map("n", "n", "nzzzv", opts)
map("n", "N", "Nzzzv", opts)
