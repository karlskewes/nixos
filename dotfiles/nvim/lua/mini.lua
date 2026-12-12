-- useful for CSV's and tables, visual select -> ga, -> :set nowrap
require('mini.align').setup()

-- diff_base is the jj revision that mini.diff compares buffers against. Set it
-- with :DiffBase. When it is nil, mini.diff uses the Git index.
local diff_base = 'trunk()'

-- jj_source sets the reference text to the buffer file at diff_base. A file
-- that does not exist at diff_base gets empty reference text. When attach
-- fails, mini.diff uses the next source. vim.b.minidiff_jj_base holds the
-- revision of the reference text, or nil when the jj source is not in use.
local jj_source = {
  name = 'jj',
  attach = function(buf_id)
    vim.b[buf_id].minidiff_jj_base = nil
    local path = vim.api.nvim_buf_get_name(buf_id)
    if diff_base == nil or vim.fn.filereadable(path) == 0 then
      return false
    end
    local fileset = 'file:"' .. vim.fs.basename(path):gsub('[\\"]', '\\%0') .. '"'
    local res = vim
      .system(
        { 'jj', 'file', 'show', '--ignore-working-copy', '-r', diff_base, '--', fileset },
        { cwd = vim.fs.dirname(path), text = true }
      )
      :wait()
    if res.code == 0 then
      MiniDiff.set_ref_text(buf_id, res.stdout)
    elseif res.stderr:find('No such path', 1, true) then
      MiniDiff.set_ref_text(buf_id, '')
    else
      return false
    end
    vim.b[buf_id].minidiff_jj_base = diff_base
  end,
}

require('mini.diff').setup({
  source = { jj_source, require('mini.diff').gen_source.git() },
  view = {
    style = 'sign',
    signs = { add = '+', change = '~', delete = '-' },
  },
})
-- jj commands in other terminals can move diff_base, so read the base text
-- again when nvim gets focus.
vim.api.nvim_create_autocmd('FocusGained', {
  desc = 'Refresh mini.diff jj base text',
  callback = function()
    for _, buf_id in ipairs(vim.api.nvim_list_bufs()) do
      if (vim.b[buf_id].minidiff_summary or {}).source_name == 'jj' then
        jj_source.attach(buf_id)
      end
    end
  end,
})

-- :Git commands.
require('mini.git').setup()

vim.keymap.set('n', '<leader>ga', '<CMD>Git add %<CR>', { desc = '[G]it [a]dd buffer' })
vim.keymap.set('n', '<leader>gA', '<CMD>Git add -A<CR>', { desc = '[G]it [A]dd all files' })
vim.keymap.set('n', '<leader>gd', '<CMD>Git diff %<CR>', { desc = '[G]it [d]iff buffer' })
vim.keymap.set('n', '<leader>gD', '<CMD>Git diff<CR>', { desc = '[G]it [D]iff all files' })
-- show evaluation of line or selection, on commit hash to inspect full hash,
-- on deleted line in git log to show file as was before commit.
vim.keymap.set(
  'n',
  '<leader>gg',
  '<CMD>lua MiniGit.show_at_cursor()<CR>',
  { desc = '[G]it show at cursor' }
)
vim.keymap.set('n', '<leader>gl', '<CMD>Git log --oneline<CR>', { desc = '[G]it [l]og --oneline' })
vim.keymap.set(
  'n',
  '<leader>go',
  '<CMD>lua MiniDiff.toggle_overlay()<CR>',
  { desc = '[G]it [o]verlay' }
)
vim.keymap.set('n', '<leader>gr', '<CMD>Git reset %<CR>', { desc = '[G]it [r]eset buffer' })
vim.keymap.set('n', '<leader>gs', '<CMD>Git status<CR>', { desc = '[G]it [s]tatus' })
-- :DiffBase {rev} compares buffers against jj revision {rev}, for example
-- trunk() or main@origin. :DiffBase without {rev} uses the Git index.
vim.api.nvim_create_user_command('DiffBase', function(opts)
  if opts.args ~= '' then
    local res = vim
      .system({ 'jj', 'file', 'show', '--ignore-working-copy', '-r', opts.args, '--', 'none()' })
      :wait()
    if res.code ~= 0 then
      return vim.notify(res.stderr, vim.log.levels.ERROR)
    end
  end
  diff_base = opts.args ~= '' and opts.args or nil
  for _, buf_id in ipairs(vim.api.nvim_list_bufs()) do
    if MiniDiff.get_buf_data(buf_id) ~= nil then
      MiniDiff.disable(buf_id)
      MiniDiff.enable(buf_id)
    end
  end
  vim.notify('Diff base: ' .. (diff_base or 'Git index'))
end, { nargs = '?', desc = 'Set mini.diff jj base revision' })
vim.keymap.set('n', '<leader>gb', function()
  vim.cmd('DiffBase ' .. (diff_base == nil and 'trunk()' or ''))
end, { desc = '[G]it diff [b]ase toggle trunk()' })
-- base_win_of returns the <leader>gv base window of window win, or nil.
local function base_win_of(win)
  local base_win = vim.w[win].minidiff_base_win
  if
    base_win
    and vim.api.nvim_win_is_valid(base_win)
    and vim.b[vim.api.nvim_win_get_buf(base_win)].minidiff_base
  then
    return base_win
  end
end
-- show_base puts the mini.diff reference text of the buffer in window win into
-- base_win, and turns on diff mode in both windows. The Git source sets the
-- reference text asynchronously, so show_base waits up to 500 ms for it. When
-- the buffer has no reference text, show_base closes base_win.
local function show_base(win, base_win)
  local buf_id = vim.api.nvim_win_get_buf(win)
  local ref_text
  vim.wait(500, function()
    ref_text = (MiniDiff.get_buf_data(buf_id) or {}).ref_text
    return ref_text ~= nil
  end)
  if ref_text == nil then
    vim.api.nvim_win_close(base_win, true)
    return vim.notify('No mini.diff reference text', vim.log.levels.WARN)
  end
  local base_buf = vim.api.nvim_win_get_buf(base_win)
  local lines = vim.split(ref_text:sub(1, -2), '\n', { plain = true })
  vim.api.nvim_buf_set_lines(base_buf, 0, -1, false, lines)
  vim.bo[base_buf].filetype = vim.bo[buf_id].filetype
  -- Name the base buffer <base>:<path>, for example trunk():src/main.rs. When
  -- another base buffer has that name, add the buffer number.
  local name = (vim.b[buf_id].minidiff_jj_base or 'index')
    .. ':'
    .. vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf_id), ':.')
  if not pcall(vim.api.nvim_buf_set_name, base_buf, name) then
    vim.api.nvim_buf_set_name(base_buf, name .. ' #' .. base_buf)
  end
  -- A hidden buffer stays in the diff after ]q. diffoff! removes it.
  vim.api.nvim_win_call(win, function()
    vim.cmd('diffoff!')
  end)
  for _, w in ipairs({ base_win, win }) do
    vim.api.nvim_win_call(w, function()
      vim.cmd('diffthis')
    end)
  end
end
-- show the mini.diff reference text and the buffer side by side in diff mode.
-- When the window already has a base window, show the base text in it again.
vim.keymap.set('n', '<leader>gv', function()
  if (MiniDiff.get_buf_data(0) or {}).ref_text == nil then
    return vim.notify('No mini.diff reference text', vim.log.levels.WARN)
  end
  local win = vim.api.nvim_get_current_win()
  if base_win_of(win) == nil then
    vim.cmd('leftabove vnew')
    vim.bo.buftype, vim.bo.bufhidden = 'nofile', 'wipe'
    vim.b.minidiff_base = true
    vim.w[win].minidiff_base_win = vim.api.nvim_get_current_win()
    vim.cmd('wincmd p')
  end
  show_base(win, base_win_of(win))
end, { desc = '[G]it [v]ertical diff against base' })
-- when another buffer opens in a window that has a base window, for example
-- with ]q, show the base text of that buffer. The window keeps diff mode for
-- each buffer that it showed, so after the base window closes, turn diff mode
-- off.
vim.api.nvim_create_autocmd('BufWinEnter', {
  desc = 'Show mini.diff base text of the new buffer',
  callback = function()
    local win = vim.api.nvim_get_current_win()
    local base_win = base_win_of(win)
    if base_win then
      vim.schedule(function()
        show_base(win, base_win)
      end)
    elseif vim.w[win].minidiff_base_win and vim.wo[win].diff then
      vim.cmd('diffoff')
    end
  end,
})
-- put the files that changed since diff_base in the quickfix list. When
-- diff_base is nil, the list uses @-.
vim.keymap.set('n', '<leader>gq', function()
  local base = diff_base or '@-'
  local res = vim.system({ 'jj', 'diff', '--name-only', '--from', base }, { text = true }):wait()
  if res.code ~= 0 then
    return vim.notify(res.stderr, vim.log.levels.ERROR)
  end
  local paths = vim.split(res.stdout, '\n', { trimempty = true })
  local items = vim.tbl_map(function(path)
    return { filename = path }
  end, paths)
  vim.fn.setqflist({}, ' ', { title = 'jj diff --from ' .. base, items = items })
  vim.cmd('copen')
end, { desc = '[G]it changed files to [q]uickfix' })

require('mini.icons').setup()
require('mini.indentscope').setup({
  draw = {
    animation = require('mini.indentscope').gen_animation.none(),
  },
})
-- consider:
-- 1. a keymap to toggle enable/disable
-- 2. language specific settings, like <> for Rust.
require('mini.pairs').setup()
-- Send all to quickfix
-- <query> (e.g: files with `after/`)
-- <C-a> to select all (mark_all)
-- (optional) <C-u> to clear query (keeps marked), then new query (`tiny/`), mark_all, <repeat>
-- <M-CR> to send to quickfix if appropriate (choose_marked) (`after/` and `tiny/`)
require('mini.pick').setup()
require('mini.extra').setup() -- extra pickers for mini.pick
require('mini.splitjoin').setup()
require('mini.statusline').setup()

-- :MiniVisits
-- find_git_root finds the git root directory starting with the provided file and
-- falling back to the current working directory.
---@param current_file string
---@return string
local function find_git_root(current_file)
  local current_dir
  local cwd = vim.fn.getcwd()
  if current_file == '' then
    current_dir = cwd
  else
    -- Extract the directory from the current file's path
    current_dir = vim.fn.fnamemodify(current_file, ':h')
  end

  -- Find the git root directory from the current file or dir path
  local cmd = { 'git', '-C', vim.fn.escape(current_dir, ' '), 'rev-parse', '--show-toplevel' }
  local result = vim.system(cmd, { text = true }):wait()
  if result.code ~= 0 then
    return current_dir
  end

  return vim.trim(result.stdout)
end

-- strip_git_root_path takes a git root directory and returns
-- a function that strips the git root off the incoming path.
---@param git_root string
---@return function<string>: fn(path)
local strip_git_root_path = function(git_root)
  local escaped_git_root = git_root:gsub('%-', '%%-') -- escape hyphen (non-greedy match char)
  return function(path)
    local trimmed_path, _ = path:gsub(escaped_git_root, '')
    return trimmed_path:gsub('^/', '') -- trim leading '/' if any.
  end
end

-- git_relative_source_items converts MiniVisits.list_paths() list/table with
-- absolute paths into a MiniPick table with relative paths displayed (text)
-- and underlying absolute paths (path) for navigation.
---@param items table
---@return table
local function git_relative_source_items(items)
  local git_root = find_git_root('')
  local strip_git_root = strip_git_root_path(git_root)
  local new_items = {}

  for _, v in ipairs(items) do
    table.insert(new_items, { path = v, text = strip_git_root(v) })
  end

  return new_items
end

local alphabetical_sort = function(path_data_arr)
  local sorted_paths = vim.deepcopy(path_data_arr)
  table.sort(sorted_paths, function(a, b)
    return a.path < b.path
  end)
  return sorted_paths
end

require('mini.visits').setup({
  list = { sort = alphabetical_sort },
  track = { event = '' }, -- disable automatic path registration
})

vim.keymap.set(
  'n',
  '<leader>va',
  '<CMD>lua MiniVisits.register_visit()<CR>',
  { desc = '[V]isits [a]dd' }
)
vim.keymap.set(
  'n',
  '<leader>vd',
  function()
    local picker = require('mini.pick')
    local visits = require('mini.visits')

    -- remove_paths calls `mini.visits.remove_path(path)` for each item in the provided table.
    -- The table can either by a flat list of absolute paths which is the default
    -- `mini.visits.list_paths()` or it can be a `mini.pick` `source.items` table.
    ---@param items table
    local remove_paths = function(items)
      for _, v in ipairs(items) do
        local path = nil
        if type(v) == 'table' then
          -- per git_relative_source_items()
          -- { path = '/abs/path/to/file', text = 'file' }
          if v.path ~= nil then
            path = v.path
          end
        else
          path = v
        end

        if path ~= nil then
          visits.remove_path(path)
        end
      end

      picker.set_picker_items(git_relative_source_items(visits.list_paths()))
      return true
    end

    picker.setup({
      source = {
        items = git_relative_source_items(visits.list_paths()),
        choose = function(item)
          return remove_paths({ item })
        end,
        choose_marked = remove_paths,
      },
    })

    picker.start()
  end, --
  { desc = '[V]isits [d]elete paths' }
)
vim.keymap.set(
  'n',
  '<leader>vn',
  '<CMD>lua MiniVisits.iterate_paths("forward", nil, { wrap = true })<CR>',
  { desc = '[V]isits [n]ext [<C-.>]' }
)
vim.keymap.set(
  'n',
  '<C-.>',
  '<CMD>lua MiniVisits.iterate_paths("forward", nil, { wrap = true })<CR>',
  { desc = '[V]isits [n]ext' }
)
vim.keymap.set(
  'n',
  '<leader>vp',
  '<CMD>lua MiniVisits.iterate_paths("backward", nil, { wrap = true })<CR>',
  { desc = '[V]isits [p]revious [<C-,>]' }
)
vim.keymap.set(
  'n',
  '<C-,>',
  '<CMD>lua MiniVisits.iterate_paths("backward", nil, { wrap = true })<CR>',
  { desc = '[V]isits [p]revious' }
)
vim.keymap.set(
  'n',
  '<leader>vr',
  '<CMD>lua MiniVisits.remove_path()<CR>',
  { desc = '[V]isits [r]emove path' }
)
vim.keymap.set(
  'n',
  '<leader>vs',
  function()
    local picker = require('mini.pick')
    local visits = require('mini.visits')

    picker.setup({
      source = {
        items = git_relative_source_items(visits.list_paths()),
        choose = picker.default_choose,
        choose_marked = picker.default_choose_marked,
      },
    })

    picker.start()
  end, --
  -- <leader>vd keymap overrides choose functions, so vd -> vs will continue to delete
  -- marked. For now, just set picker back to defaults so selected will be edited.
  -- '<CMD>lua MiniPick.start({ source = { items = MiniVisits.list_paths()}})<CR>',
  { desc = '[V]isits [s]elect path' }
)

-- git_root utilises fzf-lua to return the git root, falling back to the
-- current working directory.
---@return string
-- local function git_root_or_cwd()
--   local path = fzf.path.git_root(vim.loop.cwd(), true)
--   if path == nil then
--     return vim.fn.getcwd()
--   end
--
--   return path
-- end

-- See `:help fzf-lua-commands`
vim.keymap.set(
  'n',
  '<leader>?',
  '<Cmd>Pick oldfiles<CR>',
  { desc = '[?] Find recently opened files' }
)
vim.keymap.set(
  'n',
  '<leader>sl',
  '<Cmd>Pick buf_lines scope="current"<CR>',
  { desc = '[S]earch buffer lines (current)' }
)
vim.keymap.set(
  'n',
  '<leader>sL',
  '<Cmd>Pick buf_lines scope="all"<CR>',
  { desc = '[S]earch buffer lines (all)' }
)
vim.keymap.set('n', '<leader><space>', '<Cmd>Pick buffers<CR>', { desc = '[ ] Pick Buffers' })
vim.keymap.set('n', '<leader>sb', '<Cmd>Pick buffers<CR>', { desc = '[S]earch [B]uffers' })
vim.keymap.set('n', '<leader>sd', '<Cmd>Pick diagnostic<CR>', { desc = '[S]earch [D]iagnostics' })
vim.keymap.set('n', '<leader>sF', '<Cmd>Pick files<CR>', { desc = '[S]earch [F]iles' })
-- jj workspaces without a Git worktree have .jj but no .git.
vim.keymap.set('n', '<leader>sf', function()
  local picker = require('mini.pick')
  if not vim.fs.root(0, '.git') and vim.fs.root(0, '.jj') then
    picker.builtin.cli(
      { command = { 'jj', '--no-pager', 'file', 'list' } },
      { source = { name = 'jj files' } }
    )
  else
    vim.cmd('Pick git_files')
  end
end, { desc = '[S]earch git/jj [f]iles' })
vim.keymap.set('n', '<leader>sh', '<Cmd>Pick help<CR>', { desc = '[S]earch [H]elp' })
vim.keymap.set('n', '<leader>sk', '<Cmd>Pick keymaps<CR>', { desc = '[S]earch [K]eymaps' })
vim.keymap.set('n', '<leader>sG', '<Cmd>Pick grep_live<CR>', { desc = '[S]earch by [G]rep' })
vim.keymap.set(
  'n',
  '<leader>sg',
  '<Cmd>Pick grep_live<CR>', -- todo git files?
  { desc = '[S]earch by [G]rep' }
)
vim.keymap.set('n', '<leader>sn', function()
  local working_dir = vim.fn.stdpath('config')
  local picker = require('mini.pick')
  picker.setup({
    source = { cwd = working_dir },
  })

  picker.start()
end, { desc = '[S]earch [N]eovim files' }) -- TODO: not working, grab new picker var?
vim.keymap.set('n', '<leader>sq', '<Cmd>Pick list="quickfix"<CR>', { desc = '[S]earch [q]uickfix' })
vim.keymap.set('n', '<leader>sr', '<Cmd>Pick resume<CR>', { desc = '[S]earch [R]esume' })
-- vim.keymap.set('n', '<leader>ss', picker.builtin, { desc = '[S]earch [S]elect' }) -- TODO: not available?
vim.keymap.set('n', '<leader>sv', '<Cmd>Pick git_commits<CR>', { desc = '[S]earch [v]cs' })
vim.keymap.set(
  'n',
  '<leader>sv<CR>',
  '<Cmd>Pick git_commits<CR>',
  { desc = '[S]earch [v]cs commits' }
)
-- vim.keymap.set('n', '<leader>svb', picker.git_bcommits, { desc = '[S]earch [v]cs [b]uffer' })
vim.keymap.set(
  'n',
  '<leader>svc',
  '<Cmd>Pick git_commits<CR>',
  { desc = '[S]earch [v]cs [c]ommits' }
)
vim.keymap.set('n', '<leader>svh', '<Cmd>Pick git_hunks<CR>', { desc = '[S]earch [v]cs [h]unks' })
-- Not implemented: https://github.com/nvim-mini/mini.nvim/issues/550#issuecomment-1805477794
-- vim.keymap.set('n', '<leader>svs', picker.git_status, { desc = '[S]earch [v]cs status' })
-- vim.keymap.set('n', '<leader>svS', picker.git_stash, { desc = '[S]earch [v]cs [S]tash' })
-- `builtin.grep` leaves the query box empty, so the search term is invisible.
-- `grep_live` uses the query as the `rg` pattern. Prefill it on picker start.
-- `method = 'plain'` matches the word literally. `<C-e>` switches to regex.
local function grep_word(word)
  local picker = require('mini.pick')
  vim.api.nvim_create_autocmd('User', {
    pattern = 'MiniPickStart',
    once = true,
    callback = function()
      picker.set_picker_query({ word })
    end,
  })
  picker.builtin.grep_live({ method = 'plain' })
end
vim.keymap.set('n', '<leader>sw', function()
  grep_word(vim.fn.expand('<cword>'))
end, { desc = '[S]earch current [w]ord' })
vim.keymap.set('n', '<leader>sW', function()
  grep_word(vim.fn.expand('<cWORD>'))
end, { desc = '[S]earch current [W]ord' })
