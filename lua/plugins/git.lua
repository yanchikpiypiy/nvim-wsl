-- Fugitive: :Git status window (s stage, u unstage, = diff, cc commit) + any :Git command.
return {
    "tpope/vim-fugitive",
    cmd = { "Git", "G", "Gdiffsplit", "Gvdiffsplit", "Gread", "Gwrite", "Gclog" },
    keys = {
        { "<leader>gg", "<cmd>Git<CR>", desc = "Git status (fugitive)" },
    },
}
