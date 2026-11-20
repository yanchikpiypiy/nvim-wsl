-- The sidebar: rendering, its window, opening files from it, and its keys.
local u = require("review.util")

local M = {}

M.WIDTH = 46
local ns = vim.api.nvim_create_namespace("gitreview")

local function define_hl()
    for name, link in pairs({
        GitReviewTitle = "Title", GitReviewHeader = "Label", GitReviewDim = "Comment",
        GitReviewAdd = "Added", GitReviewDel = "Removed", GitReviewMod = "Changed",
        GitReviewViewed = "DiagnosticOk", GitReviewLocal = "DiagnosticWarn", GitReviewKey = "Special",
    }) do
        vim.api.nvim_set_hl(0, name, { link = link, default = true })
    end
end
define_hl()
vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("GitReviewHl", { clear = true }),
    callback = define_hl,
})

local function viewed_key(s, f) return s.tree .. "|" .. s.base .. "|" .. f.path end

-- ── rendering ───────────────────────────────────────────────────────────────
local ST_HL = { A = "GitReviewAdd", ["?"] = "GitReviewAdd", D = "GitReviewDel" }

local HELP = {
    { "<CR> o", "open file · on a commit: review it" },
    { "p", "diff preview (delta)" },
    { "v", "mark viewed" },
    { "]r [r", "next / prev file (from anywhere)" },
    { "]c [c", "next / prev hunk (in the file)" },
    { "s", "change scope" },
    { "w", "review another branch / PR / worktree" },
    { "l", "start Roslyn in this review copy (off by default)" },
    { "r", "refresh (re-resolve base)" },
    { "q", "hide panel (<leader>gn reopens)" },
    { "Q", "end review" },
}

function M.render(s)
    if not (s.buf and vim.api.nvim_buf_is_valid(s.buf)) then return end
    local lines, hls, map = {}, {}, {}
    local function line(parts, item)
        local text = ""
        for _, p in ipairs(parts) do
            if p[2] then hls[#hls + 1] = { #lines, #text, #text + #p[1], p[2] } end
            text = text .. p[1]
        end
        lines[#lines + 1] = text
        map[#lines] = item
    end

    local where = s.tree == s.origin.tree and "this tree" or vim.fn.fnamemodify(s.tree, ":~")
    line({ { " REVIEW ", "GitReviewTitle" }, { s.label or "", "GitReviewHeader" } })
    line({ { " " .. where .. "  ·  base " .. (s.base or "?"):sub(1, 7), "GitReviewDim" } })

    if not s.files then
        line({})
        line({ { " loading…", "GitReviewDim" } })
    else
        local add, del, dirty, seen = 0, 0, 0, 0
        for _, f in ipairs(s.files) do
            add, del = add + (f.add or 0), del + (f.del or 0)
            if f.dirty then dirty = dirty + 1 end
            if s.viewed[viewed_key(s, f)] then seen = seen + 1 end
        end
        local sum = { { " " .. #s.files .. " files  " }, { "+" .. add, "GitReviewAdd" }, { " " }, { "-" .. del, "GitReviewDel" } }
        if dirty > 0 then sum[#sum + 1] = { "  ● " .. dirty .. " uncommitted", "GitReviewLocal" } end
        sum[#sum + 1] = { "  ✓ " .. seen .. "/" .. #s.files, "GitReviewViewed" }
        line(sum)
        line({})
        line({ { " Files", "GitReviewTitle" } })
        if #s.files == 0 then line({ { "   nothing changed", "GitReviewDim" } }) end
        for _, f in ipairs(s.files) do
            local seen_f = s.viewed[viewed_key(s, f)]
            local parts = {
                { seen_f and " ✓ " or "   ", "GitReviewViewed" },
                { f.status .. " ", ST_HL[f.status] or "GitReviewMod" },
                { vim.fs.basename(f.path), seen_f and "GitReviewDim" or nil },
            }
            local dir = vim.fs.dirname(f.path)
            if dir ~= "." then parts[#parts + 1] = { " " .. dir, "GitReviewDim" } end
            if f.status == "?" then
                parts[#parts + 1] = { "  new", "GitReviewAdd" }
            elseif f.add then
                parts[#parts + 1] = { "  +" .. f.add, "GitReviewAdd" }
                parts[#parts + 1] = { " -" .. f.del, "GitReviewDel" }
            elseif f.status ~= "D" then
                parts[#parts + 1] = { "  bin", "GitReviewDim" }
            end
            if f.dirty and s.scope.kind ~= "local" then parts[#parts + 1] = { " ●", "GitReviewLocal" } end
            line(parts, { file = f })
        end
        if #s.commits > 0 then
            line({})
            line({ { " Commits (" .. #s.commits .. ")", "GitReviewTitle" } })
            for _, c in ipairs(s.commits) do
                line({ { "   " .. c.sha, "GitReviewKey" }, { "  " .. c.subject }, { "  " .. c.when, "GitReviewDim" } },
                    { commit = c })
            end
        end
    end

    line({})
    if s.help then
        for _, h in ipairs(HELP) do
            line({ { string.format(" %-7s", h[1]), "GitReviewKey" }, { h[2], "GitReviewDim" } })
        end
    else
        line({ { " ?", "GitReviewKey" }, { " help  ", "GitReviewDim" }, { "s", "GitReviewKey" }, { " scope  ", "GitReviewDim" },
            { "w", "GitReviewKey" }, { " tree  ", "GitReviewDim" }, { "Q", "GitReviewKey" }, { " end", "GitReviewDim" } })
    end

    -- keep the cursor on the same file across re-renders
    local win = s.win and vim.api.nvim_win_is_valid(s.win) and s.win or nil
    local keep = win and s.map and s.map[vim.api.nvim_win_get_cursor(win)[1]]
    keep = keep and keep.file and keep.file.path

    vim.bo[s.buf].modifiable = true
    vim.api.nvim_buf_set_lines(s.buf, 0, -1, false, lines)
    vim.bo[s.buf].modifiable = false
    vim.api.nvim_buf_clear_namespace(s.buf, ns, 0, -1)
    for _, h in ipairs(hls) do
        vim.api.nvim_buf_set_extmark(s.buf, ns, h[1], h[2], { end_col = h[3], hl_group = h[4] })
    end
    s.map = map

    if win and keep then
        for lnum, it in pairs(map) do
            if it.file and it.file.path == keep then
                pcall(vim.api.nvim_win_set_cursor, win, { lnum, 0 })
                break
            end
        end
    end
end

-- ── windows ─────────────────────────────────────────────────────────────────
function M.panel_win(s)
    return s.win and vim.api.nvim_win_is_valid(s.win) and s.win or nil
end

function M.is_normal_win(w)
    return vim.api.nvim_win_get_config(w).relative == ""
        and vim.bo[vim.api.nvim_win_get_buf(w)].buftype == ""
end

function M.main_win(s)
    if s.main_win and vim.api.nvim_win_is_valid(s.main_win) and s.main_win ~= s.win then return s.main_win end
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if w ~= s.win and M.is_normal_win(w) then
            s.main_win = w
            return w
        end
    end
    s.main_win = vim.api.nvim_open_win(vim.api.nvim_create_buf(true, false), false, { split = "right", win = s.win })
    if M.panel_win(s) then vim.api.nvim_win_set_width(s.win, M.WIDTH) end
    return s.main_win
end

local function preview(s, f)
    local cols, rows = math.floor(vim.o.columns * 0.85), math.floor(vim.o.lines * 0.8)
    local cmd = f.status == "?"
        and ("git diff --no-ext-diff --no-index -- /dev/null " .. vim.fn.shellescape(f.path))
        or ("git diff --no-ext-diff " .. vim.fn.shellescape(s.base) .. " -- " .. vim.fn.shellescape(f.path))
    cmd = cmd .. " | delta --paging=never --width=" .. (cols - 2)
    local b = vim.api.nvim_create_buf(false, true)
    local w = vim.api.nvim_open_win(b, true, {
        relative = "editor", width = cols, height = rows, border = "rounded",
        row = math.floor((vim.o.lines - rows) / 2), col = math.floor((vim.o.columns - cols) / 2),
        title = " " .. f.path .. "  (q to close) ", title_pos = "center",
    })
    vim.fn.jobstart({ "sh", "-c", cmd }, { term = true, cwd = s.tree })
    for _, k in ipairs({ "q", "<Esc>" }) do
        vim.keymap.set("n", k, function() pcall(vim.api.nvim_win_close, w, true) end, { buffer = b, nowait = true })
    end
end

-- A deleted file has nothing to `:edit`, so it was the one status that never
-- opened in the main window -- <CR> could only ever throw the delta float at
-- you. Load the base version into a scratch buffer instead, so it reads like
-- any other file: searchable, yankable, treesitter-highlighted. `p` still gives
-- the diff.
local function open_deleted(s, f)
    s.gone = s.gone or {}
    local buf = s.gone[f.path]
    if not (buf and vim.api.nvim_buf_is_valid(buf)) then
        local lines = u.git(s.tree, { "show", s.base .. ":" .. f.path })
        if not lines then
            u.notify("No content for " .. f.path .. " at " .. s.base, vim.log.levels.WARN)
            return preview(s, f)
        end
        buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        pcall(vim.api.nvim_buf_set_name, buf, f.path .. "  (deleted)")
        vim.bo[buf].buftype = "nofile"
        vim.bo[buf].swapfile = false
        vim.bo[buf].filetype = vim.filetype.match({ filename = f.path }) or ""
        vim.bo[buf].modifiable = false
        s.gone[f.path] = buf
    end
    local w = M.main_win(s)
    vim.api.nvim_set_current_win(w)
    vim.api.nvim_win_set_buf(w, buf)
end

function M.open_file(s, f)
    if f.status == "D" then return open_deleted(s, f) end
    vim.api.nvim_set_current_win(M.main_win(s))
    vim.cmd("edit " .. vim.fn.fnameescape(vim.fs.joinpath(s.tree, f.path)))
end

function M.focus_panel_on(s, f)
    local w = M.panel_win(s)
    if not (w and s.map) then return end
    for lnum, it in pairs(s.map) do
        if it.file == f then return pcall(vim.api.nvim_win_set_cursor, w, { lnum, 0 }) end
    end
end

function M.item_at_cursor(s)
    return s.map and s.map[vim.api.nvim_win_get_cursor(0)[1]]
end

-- ── keys + show ─────────────────────────────────────────────────────────────
local function set_keys(s, b)
    local R = require("review")
    local pickers = require("review.pickers")
    local function k(lhs, fn, desc) vim.keymap.set("n", lhs, fn, { buffer = b, nowait = true, silent = true, desc = desc }) end
    local function on_item(fn)
        return function()
            local it = M.item_at_cursor(s)
            if it then fn(it) end
        end
    end
    local open = on_item(function(it)
        if it.file then M.open_file(s, it.file) elseif it.commit then R.review_commit(it.commit.sha) end
    end)
    k("<CR>", open, "Open")
    k("o", open, "Open")
    k("p", on_item(function(it) if it.file then preview(s, it.file) end end), "Diff preview")
    k("v", on_item(function(it)
        if not it.file then return end
        local key = viewed_key(s, it.file)
        s.viewed[key] = not s.viewed[key] or nil
        M.render(s)
        local nxt = s.files[it.file.idx + 1]
        if nxt then M.focus_panel_on(s, nxt) end
    end), "Toggle viewed")
    k("s", pickers.scope_menu, "Scope")
    k("w", pickers.tree_menu, "Tree / branch / PR")
    k("l", R.enable_lsp, "Start Roslyn here")
    k("r", function() R.apply(s, s.tree, s.scope) end, "Refresh")
    k("q", R.hide, "Hide panel")
    k("Q", R.stop, "End review")
    k("?", function() s.help = not s.help; M.render(s) end, "Help")
end

function M.show(s, focus)
    if not (s.buf and vim.api.nvim_buf_is_valid(s.buf)) then
        s.buf = vim.api.nvim_create_buf(false, true)
        vim.bo[s.buf].filetype = "gitreview"
        vim.bo[s.buf].modifiable = false
        pcall(vim.api.nvim_buf_set_name, s.buf, "gitreview://panel")
        set_keys(s, s.buf)
    end
    local w = M.panel_win(s)
    if not w then
        w = vim.api.nvim_open_win(s.buf, focus, { split = "left", win = -1, width = M.WIDTH })
        local wo = vim.wo[w]
        wo.number, wo.relativenumber, wo.signcolumn, wo.foldcolumn = false, false, "no", "0"
        wo.statuscolumn, wo.wrap, wo.cursorline, wo.winfixwidth = "", false, true, true
        wo.spell, wo.list = false, false
        s.win = w
    elseif focus then
        vim.api.nvim_set_current_win(w)
    end
    M.render(s)
end

return M
