-- Review copies: detached worktrees under <parent>/<repo>.review, created per review and always cleaned up.
local u = require("review.util")

local M = {}

function M.worktrees(cwd)
    local list, cur = {}, nil
    for _, l in ipairs(u.git(cwd, { "worktree", "list", "--porcelain" }) or {}) do
        local path = l:match("^worktree (.+)$")
        if path then
            cur = { path = path }
            list[#list + 1] = cur
        elseif cur then
            cur.branch = l:match("^branch refs/heads/(.+)$") or cur.branch
            if l == "bare" then cur.bare = true end
        end
    end
    return vim.tbl_filter(function(w)
        return not w.bare and vim.fn.isdirectory(w.path) == 1
    end, list)
end

-- <parent>/<repo>.review — every review worktree lives here and is disposable.
function M.review_root(cwd)
    local common = u.first(cwd, { "rev-parse", "--path-format=absolute", "--git-common-dir" })
    if not common then return nil end
    local main = vim.fs.dirname(common)
    return vim.fs.joinpath(vim.fs.dirname(main), vim.fs.basename(main) .. ".review")
end

-- Close buffers/LSPs living in `path`, then force-remove the worktree.
local function drop_tree(cwd, path, cb)
    local root = u.realpath(path)
    local spare
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if u.under(u.realpath(vim.api.nvim_buf_get_name(b)), root) then
            for _, w in ipairs(vim.fn.win_findbuf(b)) do
                spare = spare or vim.api.nvim_create_buf(true, false)
                pcall(vim.api.nvim_win_set_buf, w, spare)
            end
            pcall(vim.api.nvim_buf_delete, b, { force = true })
        end
    end
    for _, c in ipairs(vim.lsp.get_clients()) do
        if c.root_dir and u.under(u.realpath(c.root_dir), root) then c:stop(true) end
    end
    local cmd = u.gitcmd(cwd, { "worktree", "remove", "--force", path })
    if cb then u.run(cmd, nil, cb) else vim.fn.system(cmd) end
end

-- Remove every review worktree except `keep` (list of paths); sync when `sync`.
function M.sweep(cwd, keep, sync)
    -- Before the early return: a half-failed removal leaves the folder gone but git's record of it behind.
    u.git(cwd, { "worktree", "prune" })
    local root = M.review_root(cwd)
    if not root or vim.fn.isdirectory(root) == 0 then return end
    local rroot, kept = u.realpath(root), {}
    for _, k in ipairs(keep or {}) do kept[u.realpath(k)] = true end
    local todo = {}
    for _, w in ipairs(M.worktrees(cwd)) do
        local rp = u.realpath(w.path)
        if u.under(rp, rroot) and not kept[rp] then todo[#todo + 1] = w.path end
    end
    local function finish()
        u.git(cwd, { "worktree", "prune" })
        for name, kind in vim.fs.dir(root) do
            local p = vim.fs.joinpath(root, name)
            if kind == "directory" and not kept[u.realpath(p)] and not vim.tbl_contains(todo, p)
                and (vim.fn.filereadable(p .. "/.git") == 1 or vim.fn.empty(vim.fn.readdir(p)) == 1) then
                vim.fn.delete(p, "rf")
            end
        end
        vim.uv.fs_rmdir(root)
        if sync or #todo == 0 then return end
        local left = vim.fn.isdirectory(root) == 1 and vim.fn.readdir(root) or {}
        if #left == 0 then
            u.notify(string.format("Removed %d review cop%s", #todo, #todo == 1 and "y" or "ies"))
        else
            u.notify("Couldn't remove review copies " .. table.concat(left, ", ") .. " in " .. vim.fn.fnamemodify(root, ":~")
                .. " (a file is probably still open); ending the next review retries", vim.log.levels.WARN)
        end
    end
    if sync then
        for _, p in ipairs(todo) do drop_tree(cwd, p) end
        return finish()
    end
    local pending = #todo
    if pending == 0 then return finish() end
    for _, p in ipairs(todo) do
        drop_tree(cwd, p, function()
            pending = pending - 1
            if pending == 0 then finish() end
        end)
    end
end

-- Fresh detached worktree at `rev` (never holds a branch), replacing any old copy.
function M.fresh_tree(cwd, slug, rev, cb)
    local root = M.review_root(cwd)
    if not root then return u.notify("Can't find the repo's git dir", vim.log.levels.ERROR) end
    local path = vim.fs.joinpath(root, (slug:gsub("[^%w%._-]", "-")))
    drop_tree(cwd, path)
    if vim.fn.isdirectory(path) == 1 then vim.fn.delete(path, "rf") end
    vim.fn.mkdir(root, "p")
    u.git(cwd, { "worktree", "prune" })
    u.notify("Creating review copy " .. vim.fn.fnamemodify(path, ":~") .. " …")
    u.git_async(cwd, { "worktree", "add", "--detach", path, rev }, function(out, err)
        if not out then return u.notify("worktree add failed: " .. err, vim.log.levels.ERROR) end
        cb(path)
    end)
end

return M
