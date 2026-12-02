-- Per-folder sessions: plain `nvim` reopens the folder's last files/splits (README → Sessions)
return {
    "folke/persistence.nvim",
    lazy = false,
    keys = {
        { "<leader>Sl", function() require("persistence").load() end, desc = "Session: load for this folder" },
        { "<leader>Sp", function() require("persistence").select() end, desc = "Session: pick one" },
        { "<leader>Sd", function() require("persistence").stop() end, desc = "Session: don't save this one" },
    },
    config = function()
        vim.opt.sessionoptions = { "buffers", "curdir", "tabpages", "winsize", "help", "globals", "skiprtp", "folds" }
        local p = require("persistence")
        p.setup()
        vim.api.nvim_create_autocmd("VimEnter", {
            nested = true,
            callback = function()
                if vim.fn.argc() == 0 then p.load() end
                vim.api.nvim_create_autocmd({ "BufEnter", "FocusLost" }, { callback = function() p.save() end })
            end,
        })
    end,
}
