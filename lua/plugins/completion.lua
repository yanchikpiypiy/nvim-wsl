return {
    -- Autopairs (works independently of blink)
    {
        "windwp/nvim-autopairs",
        event = "InsertEnter",
        config = function()
            require("nvim-autopairs").setup({ check_ts = true })
        end,
    },

    -- Completion; snippets use blink's built-in engine + friendly-snippets
    {
        "saghen/blink.cmp",
        dependencies = {
            "rafamadriz/friendly-snippets",
        },
        version = "*",
        opts = {
            keymap = {
                preset = "none",
                ["<C-x>"]     = { "show", "fallback" },
                ["<C-e>"]     = { "cancel", "fallback" },
                ["<CR>"]      = { "accept", "fallback" },
                ["<Tab>"]     = { "snippet_forward", "select_next", "fallback" },
                ["<S-Tab>"]   = { "snippet_backward", "select_prev", "fallback" },
            },

            appearance = {
                nerd_font_variant = "mono",
                kind_icons = {
                    Text          = "󰉿",
                    Method        = "󰆧",
                    Function      = "󰊕",
                    Constructor   = "",
                    Field         = "󰜢",
                    Variable      = "󰀫",
                    Class         = "󰠱",
                    Interface     = "",
                    Module        = "",
                    Property      = "󰜢",
                    Unit          = "󰑭",
                    Value         = "󰎠",
                    Enum          = "",
                    Keyword       = "󰌋",
                    Snippet       = "",
                    Color         = "󰏘",
                    File          = "󰈙",
                    Reference     = "󰈇",
                    Folder        = "󰉋",
                    EnumMember    = "",
                    Constant      = "󰏿",
                    Struct        = "󰙅",
                    Event         = "",
                    Operator      = "󰆕",
                    TypeParameter = "",
                },
            },

            sources = {
                default = { "lsp", "path", "snippets", "buffer" },
                providers = {
                    lsp = {
                        score_offset = 10,
                    },
                    snippets = {
                        score_offset = 50,
                        opts = { friendly_snippets = true },
                    },
                    buffer = { score_offset = -10 }, -- blink default: words from visible windows only
                },
            },

            completion = {
                ghost_text = {
                    enabled = true,
                },
                list = {
                    selection = {
                        preselect   = true,
                        auto_insert = false,
                    },
                },
                menu = {
                    draw = {
                        treesitter = { "lsp" },
                        columns = {
                            { "kind_icon",  gap = 1 },
                            { "label",      "label_description", gap = 2 },
                            { "kind" },
                        },
                    },
                },
                documentation = {
                    auto_show          = true,
                    auto_show_delay_ms = 100,
                    window = {
                        min_width   = 20,
                        max_width   = 80,
                        max_height  = 20,
                        winhighlight = "Normal:BlinkCmpDoc,FloatBorder:BlinkCmpDocBorder",
                    },
                },
            },

            signature = {
                enabled = true,
            },
        },
    },
}
