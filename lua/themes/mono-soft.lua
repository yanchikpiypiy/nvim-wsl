-- Mono Amplified (black bg, white text) with the solid-white blocks toned down:
-- selections, picker cursor row, borders and popup menus become dark greys.
return {
    name = "Mono Soft",
    desc = "black & white, no white blocks",
    base = "monochrome",
    background = "dark",
    setup = function() vim.g.monochrome_style = "amplified" end,
    highlights = function()
        local c = {
            sel    = "#2a2a2a",  -- selection / picker row
            row    = "#1a1a1a",  -- cursorline
            panel  = "#121212",  -- popup menu
            border = "#3a3a3a",
            dim    = "#7a7a7a",  -- directory part of paths, line numbers
            fg     = "#e8e8e8",
            match  = "#ffffff",
        }
        return {
            Visual       = { bg = c.sel },
            CursorLine   = { bg = c.row },
            Pmenu        = { fg = c.fg, bg = c.panel },
            PmenuSel     = { fg = c.match, bg = c.sel, bold = true },
            FloatBorder  = { fg = c.border },
            FloatTitle   = { fg = c.dim },
            WinSeparator = { fg = c.border },
            Search       = { fg = c.match, bg = "#3a3a3a" },
            IncSearch    = { fg = "#000000", bg = "#b0b0b0", bold = true },
            LineNr       = { fg = "#4a4a4a" },
            CursorLineNr = { fg = c.dim, bold = true },

            -- diffs: dark background tints only, so the code keeps its normal colours
            DiffAdd    = { bg = "#132018" },
            DiffChange = { bg = "#161b24" },
            DiffText   = { bg = "#243248" },
            DiffDelete = { fg = "#3a2424", bg = "#1c1212" },

            -- snacks picker
            SnacksPickerListCursorLine = { bg = c.sel },
            SnacksPickerBorder         = { fg = c.border },
            SnacksPickerTitle          = { fg = c.dim },
            SnacksPickerDir            = { fg = c.dim },
            SnacksPickerMatch          = { fg = c.match, bold = true, underline = true },
        }
    end,
}
