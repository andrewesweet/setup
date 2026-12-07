-- options.lua — non-default editor options.
-- LazyVim provides sensible defaults (tabstop=2, shiftwidth=2, number,
-- relativenumber, cursorline, ignorecase, smartcase, undofile,
-- splitbelow, splitright, clipboard=unnamedplus, list, listchars, etc.)
-- Only document DIVERGENCES here.

vim.opt.colorcolumn = "120"  -- visible right margin (was 100; user preference)
vim.opt.scrolloff   = 8      -- keep 8 lines of context above/below cursor

-- yaml.github filetype detection. Must run at init (here) rather than in
-- autocmds.lua: LazyVim loads config.autocmds on VeryLazy, which fires
-- AFTER cmdline-opened buffers have resolved their filetype — so a
-- `nvim .github/workflows/ci.yml` invocation would otherwise end up as
-- plain `yaml`. options.lua is loaded by LazyVim during init, before any
-- buffer filetype resolution.
-- Patterns: neovim's vim.filetype pattern matcher rejects the trailing `$`
-- end-of-string anchor (hits go to plain `yaml`). Leave the match open-ended
-- and require `.+/` at the start so we only match nested paths, never a
-- bare `.github/` string embedded in some other filename.
vim.filetype.add({
  pattern = {
    [".+/%.github/workflows/[^/]+%.ya?ml"] = "yaml.github",
    [".+/%.github/actions/[^/]+/action%.ya?ml"] = "yaml.github",
  },
  filename = {
    ["action.yml"] = "yaml.github",
    ["action.yaml"] = "yaml.github",
  },
})

-- LazyVim's treesitter setup starts highlighting for registered aliases.
vim.treesitter.language.register("yaml", "yaml.github")

-- `:DiagSources` — list every tool producing diagnostics for the current
-- buffer. Covers LSP clients (yamlls, gh_actions_ls, ty, ruff, gopls, …),
-- nvim-lint linters (actionlint, zizmor, shellcheck, …), and any other
-- source that has published extmarks via vim.diagnostic.set. Handy when
-- virtual_text shows findings from only one source and you want to
-- confirm which others have (or haven't) run.
vim.api.nvim_create_user_command("DiagSources", function()
  local buf = vim.api.nvim_get_current_buf()
  local lines = { "Diagnostic sources for buffer " .. buf .. " (ft=" .. vim.bo.filetype .. "):" }

  local lsp_clients = vim.lsp.get_clients({ bufnr = buf })
  if #lsp_clients > 0 then
    table.insert(lines, "  LSP clients:")
    for _, c in ipairs(lsp_clients) do
      table.insert(lines, string.format("    - %s (id=%d)", c.name, c.id))
    end
  else
    table.insert(lines, "  LSP clients: none")
  end

  local ok, lint = pcall(require, "lint")
  if ok then
    local linters = (lint.linters_by_ft or {})[vim.bo.filetype] or {}
    if #linters > 0 then
      table.insert(lines, "  nvim-lint linters:")
      for _, l in ipairs(linters) do
        table.insert(lines, "    - " .. l)
      end
    else
      table.insert(lines, "  nvim-lint linters: none for ft=" .. vim.bo.filetype)
    end
  end

  -- Unique sources actually appearing in current diagnostics (post-filter
  -- by whichever tool published them).
  local seen_src, src_list = {}, {}
  for _, d in ipairs(vim.diagnostic.get(buf)) do
    local s = d.source or "(no source)"
    if not seen_src[s] then
      seen_src[s] = true
      table.insert(src_list, s)
    end
  end
  if #src_list > 0 then
    table.insert(lines, "  Active diagnostics published by:")
    for _, s in ipairs(src_list) do
      table.insert(lines, "    - " .. s)
    end
  else
    table.insert(lines, "  Active diagnostics: none")
  end

  vim.api.nvim_echo(
    vim.tbl_map(function(l) return { l .. "\n" } end, lines),
    false,
    {}
  )
end, { desc = "List LSP + nvim-lint tools processing the current buffer" })

-- zizmor reports ranges that span whole jobs or the whole workflow, and
-- underlining them hides the syntax highlighting. In workflow buffers only,
-- hand Neovim's own underline handler each range clamped to its first line.
local underline = vim.diagnostic.handlers.underline
vim.diagnostic.handlers.underline = {
  show = function(ns, bufnr, diagnostics, opts)
    if vim.bo[bufnr].filetype == "yaml.github" then
      diagnostics = vim.tbl_map(function(d)
        if d.end_lnum <= d.lnum then
          return d
        end
        local line = vim.api.nvim_buf_get_lines(bufnr, d.lnum, d.lnum + 1, false)[1] or ""
        return vim.tbl_extend("force", d, { end_lnum = d.lnum, end_col = #line })
      end, diagnostics)
    end
    underline.show(ns, bufnr, diagnostics, opts)
  end,
  hide = underline.hide,
}
