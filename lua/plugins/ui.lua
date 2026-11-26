return {
    -- Key binding hints
    {
        "folke/which-key.nvim",
        event = "VeryLazy",
        opts = {
            preset = "helix",
            spec = {
                { "<leader>f", group = "File" },
                { "<leader>r", group = "Refactor" },
                { "<leader>l", group = "LSP" },
                { "<leader>g", group = "Git" },
                { "<leader>c", group = "Code" },
                { "<leader>x", group = "Trouble" },
                { "<leader>n", group = "dotNet" },
                { "<leader>m", group = "Make (C++)" },
                { "<leader>nt", group = "Test (C#)" },
                { "<leader>nd", group = "Debug" },
                { "<leader>j", group = "package.json" },
                { "<leader>u", group = "UI" },
                { "<leader>s", group = "Split" },
            },
        },
    },

    -- NOTE: fidget.nvim was removed — the snacks notifier now shows LSP progress
    -- (see the LspProgress autocmd in lua/config/autocmds.lua), so a second
    -- progress UI at the bottom-right was just duplicate messages.
}
