-- LSP configuration using the native Neovim 0.11+ API (vim.lsp.config).
-- mason-lspconfig v2 (configured in mason.lua) auto-enables installed servers;
-- the per-server settings below are merged in when each server starts.
return {
  "neovim/nvim-lspconfig",
  event = { "BufReadPre", "BufNewFile" },
  dependencies = {
    "hrsh7th/cmp-nvim-lsp",
    { "antosha417/nvim-lsp-file-operations", config = true },
  },
  config = function()
    -- Configure diagnostics display
    vim.diagnostic.config({
      virtual_text = {
        prefix = "●",
        source = "if_many",
        spacing = 4,
      },
      signs = {
        text = {
          [vim.diagnostic.severity.ERROR] = " ",
          [vim.diagnostic.severity.WARN] = " ",
          [vim.diagnostic.severity.HINT] = "󰠠 ",
          [vim.diagnostic.severity.INFO] = " ",
        },
      },
      underline = true,
      update_in_insert = false,
      severity_sort = true,
      float = {
        border = "rounded",
        source = true,
        header = "",
        prefix = "",
      },
    })

    -- Completion capabilities for every server
    vim.lsp.config("*", {
      capabilities = require("cmp_nvim_lsp").default_capabilities(),
    })

    -- Buffer-local keymaps whenever any LSP attaches
    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("UserLspConfig", { clear = true }),
      callback = function(ev)
        local keymap = vim.keymap
        local opts = { buffer = ev.buf, silent = true }

        opts.desc = "Show LSP references"
        keymap.set("n", "gR", "<cmd>Telescope lsp_references<CR>", opts)

        opts.desc = "Go to declaration"
        keymap.set("n", "gD", vim.lsp.buf.declaration, opts)

        opts.desc = "Show LSP definitions"
        keymap.set("n", "gd", "<cmd>Telescope lsp_definitions<CR>", opts)

        opts.desc = "Show LSP implementations"
        keymap.set("n", "gi", "<cmd>Telescope lsp_implementations<CR>", opts)

        opts.desc = "Show LSP type definitions"
        keymap.set("n", "gt", "<cmd>Telescope lsp_type_definitions<CR>", opts)

        opts.desc = "See available code actions"
        keymap.set({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, opts)

        opts.desc = "Smart rename"
        keymap.set("n", "<leader>rn", vim.lsp.buf.rename, opts)

        opts.desc = "Show buffer diagnostics"
        keymap.set("n", "<leader>D", "<cmd>Telescope diagnostics bufnr=0<CR>", opts)

        opts.desc = "Show line diagnostics"
        keymap.set("n", "<leader>d", vim.diagnostic.open_float, opts)

        opts.desc = "Go to previous diagnostic"
        keymap.set("n", "[d", function()
          vim.diagnostic.jump({ count = -1, float = true })
        end, opts)

        opts.desc = "Go to next diagnostic"
        keymap.set("n", "]d", function()
          vim.diagnostic.jump({ count = 1, float = true })
        end, opts)

        opts.desc = "Show documentation for what is under cursor"
        keymap.set("n", "K", vim.lsp.buf.hover, opts)

        opts.desc = "Restart LSP"
        keymap.set("n", "<leader>rs", ":LspRestart<CR>", opts)
      end,
    })

    -- ===== Per-server settings =====

    vim.lsp.config("lua_ls", {
      settings = {
        Lua = {
          runtime = { version = "LuaJIT" },
          diagnostics = { globals = { "vim" } },
          workspace = {
            library = vim.api.nvim_get_runtime_file("", true),
            checkThirdParty = false,
          },
          telemetry = { enable = false },
        },
      },
    })

    vim.lsp.config("svelte", {
      on_attach = function(client)
        vim.api.nvim_create_autocmd("BufWritePost", {
          pattern = { "*.js", "*.ts" },
          callback = function(ctx)
            client:notify("$/onDidChangeTsOrJsFile", { uri = ctx.match })
          end,
        })
      end,
    })

    vim.lsp.config("graphql", {
      filetypes = { "graphql", "gql", "svelte", "typescriptreact", "javascriptreact" },
    })

    vim.lsp.config("emmet_ls", {
      filetypes = { "html", "typescriptreact", "javascriptreact", "css", "sass", "scss", "less", "svelte" },
    })

    -- 移除純 typescript/javascript，只在有 HTML/JSX 的檔案啟用
    vim.lsp.config("tailwindcss", {
      filetypes = {
        "html",
        "typescriptreact",
        "javascriptreact",
        "css",
        "sass",
        "scss",
        "svelte",
        "heex",
        "phoenix-heex",
        "eruby",
      },
    })

    vim.lsp.config("htmx", {
      filetypes = { "html", "htmldjango", "templ" },
    })

    -- sqls is excluded from automatic_enable (see mason.lua); start manually
    -- with :LspStart sqls once connections are configured.
    vim.lsp.config("sqls", {
      on_attach = function(_, bufnr)
        local map = function(mode, lhs, rhs, desc)
          vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
        end
        map("n", "<leader>se", "<cmd>SqlsExecuteQuery<CR>", "Execute SQL query")
        map("v", "<leader>se", "<cmd>SqlsExecuteQuery<CR>", "Execute selected SQL")
        map("n", "<leader>sd", "<cmd>SqlsSwitchDatabase<CR>", "Switch database")
        map("n", "<leader>sc", "<cmd>SqlsSwitchConnection<CR>", "Switch connection")
      end,
      settings = {
        sqls = {
          connections = {
            -- Add your database connections here, e.g.:
            -- {
            --   driver = "postgresql",
            --   dataSourceName = "host=localhost port=5432 user=postgres password=pass dbname=mydb sslmode=disable",
            -- },
          },
        },
      },
    })

    local ts_watch = {
      watchFile = "useFsEvents",
      watchDirectory = "useFsEvents",
      fallbackPolling = "dynamicPriorityPolling",
      synchronousWatchDirectory = false,
      excludeDirectories = { "**/node_modules", "**/.git", "**/dist", "**/build" },
    }
    local ts_inlay = {
      parameterNames = { enabled = "none" },
      parameterTypes = { enabled = false },
      variableTypes = { enabled = false },
      propertyDeclarationTypes = { enabled = false },
      functionLikeReturnTypes = { enabled = false },
      enumMemberValues = { enabled = false },
    }

    -- vtsls: faster TypeScript language server (replaces tsserver)
    vim.lsp.config("vtsls", {
      filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
      -- 只在有 tsconfig/package.json 的專案啟動，單檔案不啟動
      root_dir = function(bufnr, on_dir)
        local root = vim.fs.root(bufnr, { "tsconfig.json", "jsconfig.json", "package.json" })
        if root then
          on_dir(root)
        end
      end,
      settings = {
        typescript = {
          tsserver = { watchOptions = ts_watch },
          referencesCodeLens = { enabled = false },
          implementationsCodeLens = { enabled = false },
          inlayHints = ts_inlay,
          updateImportsOnFileMove = { enabled = "always" },
          suggestionActions = { enabled = false },
          preferences = { importModuleSpecifier = "relative" },
        },
        javascript = {
          tsserver = { watchOptions = ts_watch },
          referencesCodeLens = { enabled = false },
          implementationsCodeLens = { enabled = false },
          inlayHints = ts_inlay,
          updateImportsOnFileMove = { enabled = "always" },
          suggestionActions = { enabled = false },
        },
        vtsls = {
          autoUseWorkspaceTsdk = true,
          enableMoveToFileCodeAction = true,
          experimental = {
            completion = {
              enableServerSideFuzzyMatch = true,
              entriesLimit = 50,
            },
            maxInlayHintLength = 30,
          },
        },
      },
    })

    vim.lsp.config("yamlls", {
      filetypes = { "yaml", "yaml.docker-compose", "yaml.gitlab", "helm" },
      -- Skip Helm template files (they have {{ }} syntax)
      root_dir = function(bufnr, on_dir)
        local fname = vim.api.nvim_buf_get_name(bufnr)
        if fname:match("/templates/") then
          return
        end
        on_dir(vim.fs.root(bufnr, ".git") or vim.fn.getcwd())
      end,
      on_attach = function(client, bufnr)
        -- helm files contain {{ }} go template syntax which yamlls can't parse
        -- keep completion but suppress false-positive diagnostics
        if vim.bo[bufnr].filetype == "helm" then
          vim.diagnostic.enable(false, {
            bufnr = bufnr,
            ns = vim.lsp.diagnostic.get_namespace(client.id),
          })
        end
      end,
      settings = {
        yaml = {
          schemaStore = {
            enable = true,
            url = "https://www.schemastore.org/api/json/catalog.json",
          },
          schemas = {
            ["https://json.schemastore.org/github-workflow.json"] = "/.github/workflows/*",
            ["https://raw.githubusercontent.com/compose-spec/compose-spec/master/schema/compose-spec.json"] = "*docker-compose*.{yml,yaml}",
            ["https://json.schemastore.org/helmfile.json"] = {
              "helmfile*.{yml,yaml}",
              "helmfile*.yaml.gotmpl",
              "helmfile*.yml.gotmpl",
            },
            ["https://json.schemastore.org/chart.json"] = "Chart.{yml,yaml}",
            ["https://json.schemastore.org/kustomization.json"] = "kustomization.{yml,yaml}",
            kubernetes = {
              "*.k8s.yaml",
              "*.k8s.yml",
              "deployment*.yaml",
              "deployment*.yml",
              "service*.yaml",
              "service*.yml",
              "ingress*.yaml",
              "configmap*.yaml",
              "secret*.yaml",
              "statefulset*.yaml",
              "daemonset*.yaml",
              "cronjob*.yaml",
              "job*.yaml",
              "rbac*.yaml",
              "*/k8s/*.yaml",
              "*/kubernetes/*.yaml",
              "*/manifests/*.yaml",
            },
          },
          validate = true,
          completion = true,
          hover = true,
        },
      },
    })

    -- Helm language server for Helm charts (handles {{ }} syntax)
    vim.lsp.config("helm_ls", {
      settings = {
        ["helm-ls"] = {
          yamlls = { path = "yaml-language-server" },
        },
      },
    })

    vim.lsp.config("pyright", {
      settings = {
        python = {
          analysis = {
            typeCheckingMode = "off",
            diagnosticSeverityOverrides = {
              reportMissingImports = "none",
              reportMissingModuleSource = "none",
              reportArgumentType = "none",
              reportUnreachable = "none",
              reportAttributeAccessIssue = "none",
              reportOptionalOperand = "none",
              reportOptionalMemberAccess = "none",
              reportIncompatibleMethodOverride = "none",
              reportReturnType = "none",
            },
          },
        },
      },
    })

    -- ruff LSP 沒有專案設定檔，會套用 ruff 預設規則集（I001/UP032/BLE001/RUF…），
    -- 與專案 flake8 標準不符；診斷交給 nvim-lint（linting.lua），LSP 只保留 code action
    vim.lsp.config("ruff", {
      init_options = {
        settings = {
          lint = { enable = false },
        },
      },
    })

    vim.lsp.config("pylsp", {
      settings = {
        pylsp = {
          plugins = {
            pycodestyle = { enabled = false },
            pyflakes = { enabled = false },
            pylint = { enabled = false },
            mccabe = { enabled = false },
          },
        },
      },
    })
  end,
}
