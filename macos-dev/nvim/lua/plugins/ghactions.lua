-- plugins/ghactions.lua — GitHub Actions tooling.
-- No LazyVim Extra covers this niche. yaml.github filetype is
-- registered in config/options.lua (load-bearing, runs at init).

return {
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      opts.servers = opts.servers or {}

      -- First-line-only underline handler lives in config/options.lua
      -- (runs at init so the override is in place before any plugin
      -- publishes diagnostics). See the comment block there for why
      -- zizmor's multi-line range findings made this necessary.

      -- Tag every diagnostic with its source ([zizmor], [actionlint],
      -- [gh_actions_ls], [ty], [ruff], …). Without this, two linters
      -- producing superficially similar messages on the same file
      -- are indistinguishable in virtual_text + float.
      --
      -- Append the rule code to every diagnostic (e.g. `[artipacked]`).
      -- Linters like zizmor and actionlint expose the audit rule name
      -- via `diagnostic.code`; that string is the googleable identifier
      -- for each finding and appears in the float popup by default, but
      -- the virtual_text trailer drops it. Add a `suffix` that puts it
      -- back — and keep `source = "always"` so the virtual_text reads
      -- `● zizmor: credential persistence [artipacked]`.
      local function code_suffix(diag)
        if diag.code and diag.code ~= "" then
          return " [" .. diag.code .. "]"
        end
        return ""
      end
      opts.diagnostics = opts.diagnostics or {}
      opts.diagnostics.virtual_text = vim.tbl_deep_extend(
        "force",
        opts.diagnostics.virtual_text or {},
        { source = "always", suffix = code_suffix }
      )
      opts.diagnostics.float = vim.tbl_deep_extend(
        "force",
        opts.diagnostics.float or {},
        { source = "always" }
      )

      opts.servers.gh_actions_ls = vim.tbl_deep_extend("force", opts.servers.gh_actions_ls or {}, {
        filetypes = { "yaml.github" },
        -- nvim-lspconfig's gh_actions_ls upstream expects the new
        -- neovim 0.11+ root_dir signature: `function(bufnr, on_dir)`
        -- and calls `on_dir(root)` when a match is found. An old-style
        -- `function(fname) return root end` is silently ignored by
        -- vim.lsp.enable — on_dir never fires, no root gets picked,
        -- autostart quietly declines to attach. (Found via divergence
        -- from upstream lspconfig spec.)
        root_dir = function(bufnr, on_dir)
          local parent = vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr))
          if
            vim.endswith(parent, "/.github/workflows")
            or vim.endswith(parent, "/.forgejo/workflows")
            or vim.endswith(parent, "/.gitea/workflows")
          then
            on_dir(parent)
            return
          end
          local root = vim.fs.root(bufnr, { ".git", ".github" })
          if root then
            on_dir(root)
          end
        end,
        -- The server crashes during `initialize` when sessionToken is absent,
        -- and accepts an empty one. Never put a real token here: it travels in
        -- the initialize request, which Neovim writes to its debug log.
        init_options = { sessionToken = "" },
      })

      -- Intentionally do NOT attach yamlls to yaml.github: yamlls has no
      -- GitHub Actions schema, so it marks every workflow-specific key
      -- (jobs, runs-on, uses, with, …) as a warning. Under LSP-based
      -- semantic highlighting that paints the whole file yellow with
      -- underlines. gh_actions_ls owns validation + completion for
      -- workflows; let yamlls stay on generic yaml only.

      return opts
    end,
  },
  {
    "mfussenegger/nvim-lint",
    opts = {
      linters_by_ft = {
        ["yaml.github"] = { "actionlint", "zizmor" },
      },
      -- DO NOT override zizmor args: nvim-lint ships with
      -- `{ "--format", "json-v1" }` and a parser that expects the
      -- json-v1 schema. Forcing plain/no-progress output made the
      -- parser emit "Expected value but found invalid token at
      -- character 1" on every save. Accept the default.
    },
  },
}
