-- What a scope means: its diff base, its label, and the files/commits it changed.
local u = require("review.util")
local gitutil = require("config.gitutil")

local M = {}

function M.resolve(tree, scope)
    local k = scope.kind
    if k == "local" then return "HEAD" end
    if k == "branch" then
        local main = gitutil.main_base(tree, true)
        if not main then return nil, "no main/master branch" end
        local mb = u.first(tree, { "merge-base", "HEAD", main })
        if not mb then return nil, "no merge-base with " .. main end
        return mb, nil, main
    end
    if k == "commit" then
        return u.first(tree, { "rev-parse", "--verify", "--quiet", scope.ref .. "^" }) or u.EMPTY_TREE
    end
    local rev = u.first(tree, { "rev-parse", "--verify", "--quiet", scope.ref .. "^{commit}" })
    if not rev then return nil, "unknown ref " .. scope.ref end
    -- Against this branch's own remote copy, compare tips: a rebased branch only shares history below the
    -- whole stack. Against any other branch, compare from where they split, or its changes show reversed.
    local picked = scope.ref:gsub("^remotes/", "")
    local branch = u.first(tree, { "rev-parse", "--abbrev-ref", "HEAD" })
    local upstream = u.first(tree, { "rev-parse", "--abbrev-ref", "HEAD@{upstream}" })
    if picked == upstream or (branch and picked == "origin/" .. branch) then return rev end
    return u.first(tree, { "merge-base", "HEAD", rev }) or rev
end

function M.make_label(tree, scope, main, name)
    local k = scope.kind
    if k == "commit" then
        return "commit " .. scope.ref:sub(1, 7) .. "  " .. (u.first(tree, { "log", "-1", "--format=%s", scope.ref }) or "")
    end
    local b = name or u.ref_name(tree)
    if k == "local" then return b .. " · uncommitted" end
    if k == "branch" then return b .. " vs " .. main end
    if k == "since" then return b .. " since " .. scope.ref:sub(1, 7) end
    return b .. " vs " .. scope.ref
end

function M.load(s, done)
    local jobs = {
        numstat = { "diff", "--numstat", "--no-renames", s.base },
        status = { "diff", "--name-status", "--no-renames", s.base },
        untracked = { "ls-files", "--others", "--exclude-standard" },
        dirty = { "diff", "--name-only", "--no-renames", "HEAD" },
    }
    if s.scope.kind == "commit" then
        jobs.log = { "log", "-1", "--format=%h%x09%s%x09%ar", "HEAD" }
    elseif s.scope.kind ~= "local" then
        jobs.log = { "log", "-200", "--format=%h%x09%s%x09%ar", s.base .. "..HEAD" }
    end
    local res, pending = {}, vim.tbl_count(jobs)
    for key, args in pairs(jobs) do
        u.git_async(s.tree, args, function(out)
            res[key] = out or {}
            pending = pending - 1
            if pending == 0 then done(res) end
        end)
    end
end

function M.build(res)
    local files, by, dirty = {}, {}, {}
    for _, p in ipairs(res.dirty) do dirty[p] = true end
    for _, l in ipairs(res.status) do
        local st, p = l:match("^(%a)%d*\t(.+)$")
        if p then
            by[p] = { path = p, status = st }
            files[#files + 1] = by[p]
        end
    end
    for _, l in ipairs(res.numstat) do
        local a, d, p = l:match("^(%S+)\t(%S+)\t(.+)$")
        if p and by[p] then by[p].add, by[p].del = tonumber(a), tonumber(d) end
    end
    for _, p in ipairs(res.untracked) do
        if not by[p] then
            by[p] = { path = p, status = "?" }
            files[#files + 1] = by[p]
        end
        dirty[p] = true
    end
    table.sort(files, function(a, b) return a.path < b.path end)
    for i, f in ipairs(files) do
        f.dirty, f.idx = dirty[f.path] or false, i
    end
    local commits = {}
    for _, l in ipairs(res.log or {}) do
        local sha, subj, when = l:match("^(%S+)\t([^\t]*)\t(.*)$")
        if sha then commits[#commits + 1] = { sha = sha, subject = subj, when = when } end
    end
    return files, commits
end

return M
