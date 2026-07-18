---@class SarifConfig
---@field patterns string[]

---@class SarifSetupOpts
---@field patterns string[]?

---@class SarifMessage
---@field text string?
---@field markdown string?

---@class SarifRegion
---@field startLine integer?
---@field startColumn integer?
---@field endLine integer?
---@field endColumn integer?

---@class SarifArtifactLocation
---@field uri string?

---@class SarifPhysicalLocation
---@field artifactLocation SarifArtifactLocation?
---@field region SarifRegion?

---@class SarifLocation
---@field physicalLocation SarifPhysicalLocation?

---@class SarifResult
---@field message string|SarifMessage?
---@field ruleId string?
---@field level string?
---@field locations SarifLocation[]?

---@class SarifRun
---@field results SarifResult[]?

---@class SarifDocument
---@field runs SarifRun[]?

---@class SarifModule
---@field namespace integer
---@field config SarifConfig
---@field enabled boolean
---@field load fun(target: string|integer)
---@field select fun()
---@field setup fun(opts: SarifSetupOpts?)

---@type SarifModule
local M = {}

M.namespace = vim.api.nvim_create_namespace('sarif_diagnostics')
M.enabled = true

---@type SarifConfig
M.config = {
  patterns = { '*.sarif' },
}

---@type table<string, boolean>
local active_files = {}

---@param path string
---@return string?
local function read_file(path)
  local file = io.open(path, 'r')
  if not file then
    return nil
  end

  local content = file:read('*all')
  file:close()
  return content
end

---@param bufnr integer
---@return string
local function get_buffer_content(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  return table.concat(lines, '\n')
end

---@param path string
---@return boolean
local function is_absolute_path(path)
  return path:sub(1, 1) == '/' or path:match('^%a:[/\\]')
end

---@param target string|integer
---@return string?, string?
local function get_source_content(target)
  if type(target) == 'number' and vim.api.nvim_buf_is_valid(target) then
    return get_buffer_content(target), vim.api.nvim_buf_get_name(target)
  end

  if type(target) == 'string' and target ~= '' then
    return read_file(target), target
  end

  local bufnr = vim.api.nvim_get_current_buf()
  return get_buffer_content(bufnr), vim.api.nvim_buf_get_name(bufnr)
end

---@param uri string?
---@param base_dir string?
---@return string?
local function resolve_path(uri, base_dir)
  if not uri or uri == '' then
    return nil
  end

  local path = uri
  if path:match('^file://') then
    path = vim.uri_to_fname(path)
  elseif path:match('^%a[%w+%.%-]*://') then
    return nil
  end

  if not is_absolute_path(path) and base_dir and base_dir ~= '' then
    path = vim.fs.joinpath(base_dir, path)
  end

  return vim.fs.normalize(vim.fn.fnamemodify(path, ':p'))
end

---@param result SarifResult
---@return string
local function extract_message(result)
  local message = result.message

  if type(message) == 'string' and message ~= '' then
    return message
  end

  if type(message) ~= 'table' then
    return 'Static Analysis Finding'
  end

  ---@cast message SarifMessage
  return message.text or message.markdown or 'Static Analysis Finding'
end

---@param level string?
---@return integer
local function severity_for(level)
  local severity_map = {
    error = vim.diagnostic.severity.ERROR,
    warning = vim.diagnostic.severity.WARN,
    note = vim.diagnostic.severity.INFO,
  }

  return severity_map[level] or vim.diagnostic.severity.INFO
end

---@param content string
---@param source_name string?
---@return table<string, vim.Diagnostic[]>?
local function diagnostics_from_sarif(content, source_name)
  local ok, data = pcall(vim.json.decode, content)
  if not ok or type(data) ~= 'table' or type(data.runs) ~= 'table' then
    return nil
  end

  ---@cast data SarifDocument
  local base_dir = source_name and source_name ~= '' and vim.fs.dirname(source_name) or vim.fn.getcwd()
  ---@type table<string, vim.Diagnostic[]>
  local diagnostics_by_file = {}

  for _, run in ipairs(data.runs or {}) do
    for _, result in ipairs(run.results or {}) do
      local message = extract_message(result)
      local rule_id = result.ruleId or 'unknown-rule'
      local severity = severity_for(result.level)

      for _, location in ipairs(result.locations or {}) do
        local physical = location.physicalLocation
        if physical and physical.artifactLocation then
          local artifact = physical.artifactLocation
          local filepath = resolve_path(artifact.uri, base_dir)
          if filepath then
            local region = physical.region or {}
            local start_line = math.max((region.startLine or 1) - 1, 0)
            local start_col = math.max((region.startColumn or 1) - 1, 0)
            local end_line = math.max((region.endLine or region.startLine or 1) - 1, start_line)
            local end_col = math.max(region.endColumn or region.startColumn or 1, start_col + 1)

            diagnostics_by_file[filepath] = diagnostics_by_file[filepath] or {}
            table.insert(diagnostics_by_file[filepath], {
              lnum = start_line,
              col = start_col,
              end_lnum = end_line,
              end_col = end_col,
              severity = severity,
              message = string.format('[%s] %s', rule_id, message),
              source = 'SARIF',
            })
          end
        end
      end
    end
  end

  return diagnostics_by_file
end

---@param diagnostics_by_file table<string, vim.Diagnostic[]>
local function publish_diagnostics(diagnostics_by_file)
  vim.diagnostic.reset(M.namespace)

  for filepath, diags in pairs(diagnostics_by_file) do
    local bufnr = vim.fn.bufadd(filepath)
    vim.diagnostic.set(M.namespace, bufnr, diags)
  end
end

---@param cwd string
---@param patterns string[]
---@param recursive boolean
---@return string[]
local function find_sarif_files(cwd, patterns, recursive)
  local files = {}
  for _, pattern in ipairs(patterns) do
    local glob = recursive and vim.fs.joinpath('**', pattern) or pattern
    for _, path in ipairs(vim.fn.globpath(cwd, glob, false, true)) do
      local normalized = vim.fs.normalize(vim.fn.fnamemodify(path, ':p'))
      files[normalized] = true
    end
  end

  local result = vim.tbl_keys(files)
  table.sort(result)
  return result
end

---@param files string[]
local function set_active_files(files)
  active_files = {}
  for _, path in ipairs(files) do
    active_files[path] = true
  end
end

---@param files string[]
local function aggregate_sarif_files(files)
  local diagnostics_by_file = {}

  for _, path in ipairs(files) do
    local content = read_file(path)
    if content and content ~= '' then
      local file_diagnostics = diagnostics_from_sarif(content, path)
      if file_diagnostics then
        for filepath, diags in pairs(file_diagnostics) do
          diagnostics_by_file[filepath] = diagnostics_by_file[filepath] or {}
          vim.list_extend(diagnostics_by_file[filepath], diags)
        end
      else
        vim.schedule(function()
          vim.notify('Failed to parse SARIF JSON: ' .. path, vim.log.levels.ERROR)
        end)
      end
    end
  end

  publish_diagnostics(diagnostics_by_file)
end

---@param enabled boolean
local function set_diagnostics_enabled(enabled)
  M.enabled = enabled
  vim.diagnostic.enable(enabled, { namespace = M.namespace })
end

---@param cwd string
---@param patterns string[]
local function load_sarif_files_in_cwd(cwd, patterns)
  local files = find_sarif_files(cwd, patterns, false)
  set_active_files(files)
  aggregate_sarif_files(files)
end

function M.select()
  local snacks = rawget(_G, 'Snacks')
  if not snacks or type(snacks.picker) ~= 'table' or type(snacks.picker.pick) ~= 'function' then
    vim.notify('Snacks.nvim is required for :SarifDiagnostics select', vim.log.levels.WARN)
    return
  end

  local cwd = vim.fn.getcwd()
  local files = find_sarif_files(cwd, M.config.patterns, true)
  local items = {}
  for _, path in ipairs(files) do
    table.insert(items, {
      text = path,
      file = path,
      selected = active_files[path] == true,
    })
  end

  snacks.picker.pick({
    title = 'SARIF files',
    items = items,
    on_show = function(picker)
      local selected = {}
      for _, item in ipairs(picker:items()) do
        local path = item.file or item.text
        if path and active_files[vim.fs.normalize(vim.fn.fnamemodify(path, ':p'))] then
          table.insert(selected, item)
        end
      end
      picker.list:set_selected(selected)
    end,
    confirm = function(picker)
      local selected = picker:selected()
      local selected_files = {}
      for _, item in ipairs(selected or {}) do
        local path = item.file or item.text
        if path then
          selected_files[vim.fs.normalize(vim.fn.fnamemodify(path, ':p'))] = true
        end
      end

      local sorted_files = vim.tbl_keys(selected_files)
      table.sort(sorted_files)
      set_active_files(sorted_files)
      picker:close()
      aggregate_sarif_files(sorted_files)
    end,
  })
end

---@param target string|integer
function M.load(target)
  ---@type string?, string?
  local content, source_name = get_source_content(target)
  if not content or content == '' then
    vim.schedule(function()
      vim.notify('SARIF file not found or empty: ' .. tostring(source_name or target), vim.log.levels.WARN)
    end)
    return
  end

  local diagnostics_by_file = diagnostics_from_sarif(content, source_name)
  if not diagnostics_by_file then
    vim.schedule(function()
      vim.notify('Failed to parse SARIF JSON: ' .. tostring(source_name or target), vim.log.levels.ERROR)
    end)
    return
  end

  local path = source_name and vim.fs.normalize(vim.fn.fnamemodify(source_name, ':p')) or nil
  if path and active_files[path] then
    aggregate_sarif_files(vim.tbl_keys(active_files))
  else
    publish_diagnostics(diagnostics_by_file)
  end
end

---@param opts SarifSetupOpts?
function M.setup(opts)
  M.config = vim.tbl_deep_extend('force', M.config, opts or {})

  load_sarif_files_in_cwd(vim.fn.getcwd(), M.config.patterns)
  set_diagnostics_enabled(M.enabled)

  local group = vim.api.nvim_create_augroup('SarifDiagnostics', { clear = true })

  vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufWritePost' }, {
    group = group,
    callback = function(args)
      local path = vim.api.nvim_buf_get_name(args.buf)
      path = path ~= '' and vim.fs.normalize(vim.fn.fnamemodify(path, ':p')) or nil
      if path and active_files[path] then
        M.load(args.buf)
      end
    end,
  })

  vim.api.nvim_create_user_command('SarifDiagnostics', function(params)
    local action = params.args ~= '' and params.args or 'toggle'

    if action == 'on' then
      set_diagnostics_enabled(true)
      return
    end

    if action == 'off' then
      set_diagnostics_enabled(false)
      return
    end

    if action == 'toggle' then
      set_diagnostics_enabled(not M.enabled)
      return
    end

    if action == 'select' then
      M.select()
      return
    end

    vim.notify('Usage: :SarifDiagnostics [on|off|toggle|select]', vim.log.levels.ERROR)
  end, {
    nargs = '?',
    force = true,
    complete = function()
      return { 'on', 'off', 'toggle', 'select' }
    end,
    desc = 'Toggle SARIF diagnostics visibility',
  })
end

return M
