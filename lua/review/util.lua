-- Git calls and path helpers shared by the review modules.
local M = {}

M.EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

function M.notify(msg, level)
    vim.notify(msg, level or vim.log.levels.INFO, { title = "Review" })
end

function M.gitcmd(cwd, args)
    return vim.list_extend({ "git", "-c", "core.quotePath=false", "-C", cwd }, args)
end

function M.git(cwd, args)
    local out = vim.fn.systemlist(M.gitcmd(cwd, args))
    if vim.v.shell_error ~= 0 then return nil end
    return out
end

function M.first(cwd, args)
    local out = M.git(cwd, args)
    return out and out[1] or nil
end

function M.run(cmd, cwd, cb)
    vim.system(cmd, { cwd = cwd, text = true }, function(r)
        vim.schedule(function() cb(r.code == 0, r.stdout or "", r.stderr or "") end)
    end)
end

function M.git_async(cwd, args, cb)
    M.run(M.gitcmd(cwd, args), nil, function(ok, out, err)
        cb(ok and vim.split(out, "\n", { trimempty = true }) or nil, err)
    end)
end

function M.realpath(p)
    return p and (vim.uv.fs_realpath(p) or vim.fs.normalize(p)) or nil
end

function M.under(path, root)
    return path ~= nil and root ~= nil and (path .. "/"):sub(1, #root + 1) == root .. "/"
end

function M.toplevel(path)
    local dir = (path and path ~= "") and vim.fs.dirname(path) or vim.fn.getcwd()
    if vim.fn.isdirectory(dir) == 0 then dir = vim.fn.getcwd() end
    return M.first(dir, { "rev-parse", "--show-toplevel" })
end

function M.ref_name(tree)
    return M.first(tree, { "symbolic-ref", "--quiet", "--short", "HEAD" })
        or M.first(tree, { "rev-parse", "--short", "HEAD" }) or "?"
end

return M
