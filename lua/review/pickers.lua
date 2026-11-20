-- The `s` (scope) and `w` (what to review) menus.
local u = require("review.util")
local wt = require("review.worktree")
local gitutil = require("config.gitutil")

local M = {}

local function pick_commit(tree, title, on_pick)
    local main = gitutil.main_base(tree, true)
    local mb = main and u.first(tree, { "merge-base", "HEAD", main })
    local fmt = "--format=%h%x09%s%x09%an%x09%ar"
    local lines = mb and u.git(tree, { "log", fmt, mb .. "..HEAD" }) or {}
    if #lines == 0 then lines = u.git(tree, { "log", fmt, "-100" }) or {} end
    local items = {}
    for _, l in ipairs(lines) do
        local sha, subj, an, ar = l:match("^(%S+)\t([^\t]*)\t([^\t]*)\t(.*)$")
        if sha then
            items[#items + 1] = { text = string.format("%s  %s  (%s, %s)", sha, subj, an, ar), sha = sha }
        end
    end
    if #items == 0 then return u.notify("No commits", vim.log.levels.WARN) end
    Snacks.picker.pick({
        title = title,
        items = items,
        format = "text",
        preview = function(ctx)
            if not ctx.item.diff then
                ctx.item.diff = vim.system(u.gitcmd(tree, { "show", "--no-color", "--no-ext-diff", ctx.item.sha }),
                    { text = true }):wait().stdout or ""
            end
            return require("snacks.picker.preview").diff(ctx)
        end,
        confirm = function(picker, item)
            picker:close()
            if item then on_pick(item.sha) end
        end,
    })
end

function M.scope_menu()
    local R = require("review")
    local s = R.s
    if not s then return end
    local choices = {
        { "Branch vs main — committed + uncommitted", function() R.set_scope({ kind = "branch" }) end },
        { "Uncommitted only — vs HEAD", function() R.set_scope({ kind = "local" }) end },
        { "One commit — isolated, in the review worktree", function()
            pick_commit(s.home, "Review one commit", R.review_commit)
        end },
        { "Since a commit — everything after it, plus uncommitted", function()
            pick_commit(s.home, "Review changes since", function(sha) R.set_scope({ kind = "since", ref = sha }) end)
        end },
        { "Against another branch — only what this branch changed since it split from it", function()
            local upstream = {}
            for _, row in ipairs(u.git(s.home, { "for-each-ref", "--format=%(refname:short)%09%(upstream:short)%09%(upstream:track)", "refs/heads/" }) or {}) do
                local name, up, track = row:match("^([^\t]*)\t([^\t]*)\t(.*)$")
                if name then upstream[name] = up == "" and "local only" or track:find("gone") and "gone" or "local" end
            end
            local label_hl = { current = "GitReviewAdd", ["local"] = "GitReviewKey", ["local only"] = "GitReviewLocal", gone = "GitReviewDel", remote = "GitReviewDim" }
            Snacks.picker.git_branches({
                all = true,
                cwd = s.home,
                title = "Review against…",
                transform = gitutil.branch_filter(s.home),
                format = function(item, picker)
                    local b = item.branch or ""
                    local label = item.current and "current" or b:match("^remotes/") and "remote" or upstream[b] or "local"
                    return vim.list_extend({ { string.format("%-11s", label), label_hl[label] } },
                        require("snacks.picker.format").git_branch(item, picker))
                end,
                confirm = function(picker, item)
                    picker:close()
                    local ref = item and (item.branch or item.commit)
                    if ref then R.set_scope({ kind = "ref", ref = vim.trim(ref) }) end
                end,
            })
        end },
    }
    vim.ui.select(choices, {
        prompt = "Review scope",
        format_item = function(c) return c[1] end,
    }, function(c) if c then c[2]() end end)
end

local function open_tree_picker(s, title, items)
    local R = require("review")
    local cwd = s.origin.tree
    if #items == 0 then return u.notify("Nothing to review under " .. title, vim.log.levels.INFO) end
    Snacks.picker.pick({
        title = title,
        items = items,
        format = "text",
        confirm = function(picker, item)
            picker:close()
            if not item then return end
            if item.kind == "here" then return R.set_home(cwd) end
            if item.kind == "tree" then return R.set_home(item.path) end
            if item.kind == "branch" then
                return wt.fresh_tree(cwd, item.name, item.ref, function(p) R.set_home(p, item.name) end)
            end
            u.notify("Fetching PR #" .. item.pr .. " …")
            u.git_async(cwd, { "fetch", "--quiet", "origin", "pull/" .. item.pr .. "/head" }, function(out, err)
                if not out then return u.notify("fetch PR #" .. item.pr .. " failed: " .. err, vim.log.levels.ERROR) end
                local sha = u.first(cwd, { "rev-parse", "FETCH_HEAD" })
                wt.fresh_tree(cwd, "pr-" .. item.pr, sha, function(p) R.set_home(p, "PR #" .. item.pr) end)
            end)
        end,
    })
end

-- Branch names already checked out in a worktree: reviewing one of those means picking its tree.
local function tree_items(cwd)
    local rroot = u.realpath(wt.review_root(cwd))
    local here = u.ref_name(cwd)
    local items = { { text = string.format("%s  (your tree)", here), kind = "here" } }
    local busy = { [here] = true }
    for _, w in ipairs(wt.worktrees(cwd)) do
        local rp = u.realpath(w.path)
        if rp ~= u.realpath(cwd) and not u.under(rp, rroot) then
            items[#items + 1] = {
                text = string.format("%s  %s", w.branch or "(detached)", vim.fn.fnamemodify(w.path, ":~")),
                kind = "tree", path = w.path,
            }
            if w.branch then busy[w.branch] = true end
        end
    end
    return items, busy
end

local function merged_refs(cwd, main)
    local merged = {}
    for _, b in ipairs(u.git(cwd, { "branch", "-a", "--merged", main, "--format=%(refname)" }) or {}) do
        merged[vim.trim(b)] = true
    end
    return merged
end

-- Unmerged, newest first, with commits ahead and last subject.
local function local_branch_items(cwd)
    local main = gitutil.main_base(cwd, true)
    if not main then return {} end
    local _, busy = tree_items(cwd)
    local merged = merged_refs(cwd, main)
    local items = {}
    for _, row in ipairs(u.git(cwd, { "for-each-ref", "--sort=-committerdate",
        "--format=%(refname:short)%09%(ahead-behind:" .. main .. ")%09%(committerdate:relative)%09%(contents:subject)",
        "refs/heads/" }) or {}) do
        local name, ahead, when, subj = row:match("^([^\t]+)\t(%d+) %d+\t([^\t]*)\t(.*)$")
        if name and not busy[name] and not merged["refs/heads/" .. name] then
            items[#items + 1] = {
                text = string.format("%s  +%s · %s · %s", name, ahead, when, subj),
                kind = "branch", name = name, ref = "refs/heads/" .. name,
            }
        end
    end
    return items
end

-- Unmerged remote branches with no local copy, newest first.
local function remote_branch_items(cwd)
    local main = gitutil.main_base(cwd, true)
    if not main then return {} end
    local _, busy = tree_items(cwd)
    local merged = merged_refs(cwd, main)
    local locals = {}
    for _, b in ipairs(u.git(cwd, { "for-each-ref", "--format=%(refname:short)", "refs/heads/" }) or {}) do
        locals[vim.trim(b)] = true
    end
    local items = {}
    for _, row in ipairs(u.git(cwd, { "for-each-ref", "--sort=-committerdate",
        "--format=%(refname:lstrip=3)%09%(committerdate:relative)%09%(contents:subject)", "refs/remotes/origin/" }) or {}) do
        local name, when, subj = row:match("^([^\t]+)\t([^\t]*)\t(.*)$")
        if name and name ~= "HEAD" and not locals[name] and not busy[name]
            and not merged["refs/remotes/origin/" .. name] then
            items[#items + 1] = {
                text = string.format("%s  %s · %s", name, when, subj),
                kind = "branch", name = name, ref = "refs/remotes/origin/" .. name,
            }
        end
    end
    return items
end

local function with_pr_items(cwd, cb)
    if vim.fn.executable("gh") == 0 then
        u.notify("gh is not installed, so open PRs can't be listed", vim.log.levels.WARN)
        return cb({})
    end
    u.notify("Loading PRs …")
    u.run({ "gh", "pr", "list", "--state", "open", "--limit", "100", "--json", "number,title,author,isDraft" },
        cwd, function(ok, out)
            local okj, prs = pcall(vim.json.decode, ok and out or "")
            local items = {}
            for _, p in ipairs(okj and type(prs) == "table" and prs or {}) do
                items[#items + 1] = {
                    text = string.format("#%d %s  (%s)%s", p.number, p.title,
                        (p.author and p.author.login) or "?", p.isDraft and " [draft]" or ""),
                    kind = "pr", pr = p.number,
                }
            end
            cb(items)
        end)
end

function M.tree_menu()
    local s = require("review").s
    if not s then return end
    local cwd = s.origin.tree
    local choices = {
        { "Worktrees — this tree and your other worktrees", function()
            open_tree_picker(s, "Review a worktree", (tree_items(cwd)))
        end },
        { "Local branches — unmerged, newest first", function()
            open_tree_picker(s, "Review a local branch", local_branch_items(cwd))
        end },
        { "Open PRs", function()
            with_pr_items(cwd, function(items) open_tree_picker(s, "Review an open PR", items) end)
        end },
        { "Remote-only branches", function()
            open_tree_picker(s, "Review a remote branch", remote_branch_items(cwd))
        end },
    }
    vim.ui.select(choices, {
        prompt = "Review what",
        format_item = function(c) return c[1] end,
    }, function(c) if c then c[2]() end end)
end

return M
