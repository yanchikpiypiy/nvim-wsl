-- Review panel: a left sidebar over what a scope changed (uncommitted and
-- untracked files included). Other branches / PRs / single commits are opened
-- in their own worktree, so your tree is never checked out from under you.
-- Keys and behaviour: README.md → "Review mode".
--   util.lua git/path helpers · worktree.lua review copies · scope.lua base + changed files
--   panel.lua sidebar + its keys · pickers.lua s/w menus · this file: session + public API

local u = require("review.util")
local wt = require("review.worktree")
local scope = require("review.scope")
local panel = require("review.panel")
local pickers = require("review.pickers")
local gitutil = require("config.gitutil")

local M = {}

local aug = vim.api.nvim_create_augroup("GitReview", { clear = true })

-- ── gitsigns base (bridge in plugins/gitsigns.lua) ──────────────────────────
local function set_base(rev, cb)
    pcall(require, "gitsigns")
    if _G.__gitsigns_apply_base then
        _G.__gitsigns_apply_base(rev, cb and vim.schedule_wrap(cb))
    elseif cb then
        vim.schedule(cb)
    end
end

-- ── session ─────────────────────────────────────────────────────────────────
-- M.s = { origin, home (tree picked with w), tree (tree shown), scope, base,
--         label, names, files, commits, viewed, buf, win, main_win, help, map, gen }
M.s = nil

function M.is_active() return M.s ~= nil end

function M.status()
    return M.s and ("REVIEW  " .. (M.s.label or "")) or ""
end

local function lualine_refresh()
    pcall(function() require("lualine").refresh() end)
end

local function refresh(s)
    if M.s ~= s then return end
    local gen = s.gen
    scope.load(s, function(res)
        if M.s ~= s or s.gen ~= gen then return end
        s.files, s.commits = scope.build(res)
        panel.render(s)
    end)
end

function M.apply(s, tree, sc)
    local base, err, main = scope.resolve(tree, sc)
    if not base then return u.notify("Can't review: " .. err, vim.log.levels.WARN) end
    s.tree, s.scope, s.base = tree, sc, base
    s.label = scope.make_label(tree, sc, main, s.names[tree])
    s.files, s.commits = nil, nil
    s.gen = (s.gen or 0) + 1
    panel.render(s)
    lualine_refresh()
    set_base(base, function() refresh(s) end)
    wt.sweep(s.origin.tree, { s.home, s.tree })
end

function M.set_scope(sc)
    local s = M.s
    if s then M.apply(s, s.home, sc) end
end

function M.set_home(path, name)
    local s = M.s
    if not s then return end
    s.home = path
    s.names[path] = name
    M.apply(s, path, { kind = "branch" })
    vim.cmd("checktime")
end

-- One commit, isolated: a detached worktree slot (reused) checked out at it.
function M.review_commit(sha)
    local s = M.s
    if not s then return end
    local full = u.first(s.home, { "rev-parse", sha })
    if not full then return u.notify("Can't resolve " .. sha, vim.log.levels.WARN) end
    wt.fresh_tree(s.origin.tree, "_commit", full, function(p)
        M.apply(s, p, { kind = "commit", ref = full })
        vim.cmd("checktime")
    end)
end

M.scope_menu = pickers.scope_menu
M.tree_menu = pickers.tree_menu

-- ── panel lifecycle ─────────────────────────────────────────────────────────
function M.jump(dir)
    local s = M.s
    if not (s and s.files and #s.files > 0) then return u.notify("No review files (<leader>gn)", vim.log.levels.WARN) end
    local idx
    if vim.api.nvim_get_current_win() == panel.panel_win(s) then
        local it = panel.item_at_cursor(s)
        idx = it and it.file and it.file.idx
    else
        local cur = u.realpath(vim.api.nvim_buf_get_name(0))
        for _, f in ipairs(s.files) do
            if u.realpath(vim.fs.joinpath(s.tree, f.path)) == cur then idx = f.idx end
        end
    end
    local n = #s.files
    local f = s.files[idx and ((idx - 1 + dir) % n) + 1 or (dir > 0 and 1 or n)]
    panel.open_file(s, f)
    panel.focus_panel_on(s, f)
    vim.api.nvim_echo({ { string.format("[%d/%d] %s", f.idx, n, f.path) } }, false, {})
end

-- Roslyn is off in review copies by default (see plugins/csharp.lua); this opts this review in.
function M.enable_lsp()
    vim.g.review_roslyn = true
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].filetype == "cs" then
            vim.api.nvim_exec_autocmds("FileType", { buffer = b, modeline = false })
        end
    end
    u.notify("Roslyn on for this review (cold start: give it a minute)")
end

function M.hide()
    local w = M.s and panel.panel_win(M.s)
    if w and not pcall(vim.api.nvim_win_close, w, false) then
        u.notify("Panel is the last window — Q ends the review", vim.log.levels.WARN)
    end
end

function M.start()
    local file = vim.api.nvim_buf_get_name(0)
    local tree = u.toplevel(file)
    if not tree then return u.notify("Not in a git repo", vim.log.levels.WARN) end
    local win = vim.api.nvim_get_current_win()
    local ok, cur = pcall(vim.api.nvim_win_get_cursor, win)
    local s = {
        origin = { win = win, file = vim.fn.filereadable(file) == 1 and file or nil, cursor = ok and cur or nil, tree = tree },
        home = tree, viewed = {}, names = {},
        main_win = panel.is_normal_win(win) and win or nil,
    }
    M.s = s
    local main = gitutil.main_base(tree, true)
    local mb = main and u.first(tree, { "merge-base", "HEAD", main })
    local on_main = not mb or mb == u.first(tree, { "rev-parse", "HEAD" })
    panel.show(s, true)
    M.apply(s, tree, { kind = on_main and "local" or "branch" })
end

function M.toggle()
    local s = M.s
    if not s then return M.start() end
    if vim.api.nvim_get_current_win() == panel.panel_win(s) then return M.hide() end
    panel.show(s, true)
end

function M.stop()
    local s = M.s
    if not s then return end
    M.s = nil
    vim.g.review_roslyn = nil
    set_base(nil)
    local o = s.origin
    local target = (o.win and vim.api.nvim_win_is_valid(o.win) and o.win ~= s.win) and o.win or panel.main_win(s)
    vim.api.nvim_set_current_win(target)
    if o.file and vim.fn.filereadable(o.file) == 1 then
        vim.cmd("edit " .. vim.fn.fnameescape(o.file))
        if o.cursor then pcall(vim.api.nvim_win_set_cursor, 0, o.cursor) end
    end
    if panel.panel_win(s) then pcall(vim.api.nvim_win_close, s.win, true) end
    if s.buf and vim.api.nvim_buf_is_valid(s.buf) then pcall(vim.api.nvim_buf_delete, s.buf, { force = true }) end
    lualine_refresh()
    u.notify("Review off")
    wt.sweep(o.tree, {})
end

-- ── autocmds + keys ─────────────────────────────────────────────────────────
local timer
vim.api.nvim_create_autocmd({ "BufWritePost", "FocusGained" }, {
    group = aug,
    callback = function()
        if not M.s then return end
        timer = timer or vim.uv.new_timer()
        timer:stop()
        timer:start(300, 0, vim.schedule_wrap(function() if M.s then refresh(M.s) end end))
    end,
})

vim.api.nvim_create_autocmd("VimLeavePre", {
    group = aug,
    callback = function()
        if M.s then wt.sweep(M.s.origin.tree, {}, true) end
    end,
})

vim.api.nvim_create_autocmd("WinEnter", {
    group = aug,
    callback = function()
        local s, w = M.s, vim.api.nvim_get_current_win()
        if s and w ~= s.win and panel.is_normal_win(w) then s.main_win = w end
    end,
})

local map = vim.keymap.set
map("n", "<leader>gn", M.toggle, { silent = true, desc = "Review panel (open / focus / hide)" })
map("n", "]r", function() M.jump(1) end, { silent = true, desc = "Next review file" })
map("n", "[r", function() M.jump(-1) end, { silent = true, desc = "Prev review file" })

return M
