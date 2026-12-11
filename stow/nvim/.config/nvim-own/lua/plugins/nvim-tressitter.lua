return {
  {
    'nvim-treesitter/nvim-treesitter',
    branch = 'main', -- the rewritten branch; required for Neovim 0.12+
    lazy = false, -- main branch does not support lazy-loading
    build = ':TSUpdate',
    config = function()
      require('nvim-treesitter').setup()

      -- Parsers to keep installed (replaces the old `ensure_installed`).
      -- install() is async and idempotent, so this is cheap on every start.
      require('nvim-treesitter').install {
        'bash',
        'c',
        'diff',
        'html',
        'lua',
        'luadoc',
        'markdown',
        'markdown_inline',
        'query',
        'vim',
        'vimdoc',
      }

      -- The module system (highlight / indent / auto_install) is gone in the
      -- main branch; do it per-buffer via a FileType autocmd. This also replaces
      -- the old `auto_install = true`: installing a parser is what links its
      -- highlight queries onto the runtimepath, so for any available-but-not-yet
      -- installed language we install it first and enable highlighting once it
      -- is ready. Without this, parsers load but have no queries -> no captures
      -- (e.g. comments and keywords end up the same colour).
      local ts = require 'nvim-treesitter'
      local ts_config = require 'nvim-treesitter.config'
      local ts_parsers = require 'nvim-treesitter.parsers'

      local function enable(buf)
        if not vim.api.nvim_buf_is_valid(buf) then
          return
        end
        -- highlight (no-op + silent if anything goes wrong)
        if not pcall(vim.treesitter.start, buf) then
          return
        end
        -- indent (experimental in the main branch, but matches the old behaviour)
        vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end

      vim.api.nvim_create_autocmd('FileType', {
        group = vim.api.nvim_create_augroup('treesitter-enable', { clear = true }),
        callback = function(args)
          local ft = vim.bo[args.buf].filetype
          if ft == '' then
            return
          end
          local lang = vim.treesitter.language.get_lang(ft) or ft
          -- only languages nvim-treesitter actually ships a parser for
          if not ts_parsers[lang] then
            return
          end
          if vim.tbl_contains(ts_config.get_installed(), lang) then
            enable(args.buf)
          else
            -- async install of parser + queries, then enable when ready
            ts.install(lang):await(vim.schedule_wrap(function(err)
              if not err then
                enable(args.buf)
              end
            end))
          end
        end,
      })
    end,
  },
  {
    'nvim-treesitter/nvim-treesitter-textobjects',
    branch = 'main',
    lazy = false,
    dependencies = { 'nvim-treesitter/nvim-treesitter' },
    config = function()
      require('nvim-treesitter-textobjects').setup {
        select = {
          lookahead = true,
        },
      }

      local select = require 'nvim-treesitter-textobjects.select'
      vim.keymap.set({ 'x', 'o' }, 'af', function()
        select.select_textobject('@function.outer', 'textobjects')
      end, { desc = 'Select outer function' })
      vim.keymap.set({ 'x', 'o' }, 'if', function()
        select.select_textobject('@function.inner', 'textobjects')
      end, { desc = 'Select inner function' })
      vim.keymap.set({ 'x', 'o' }, 'ac', function()
        select.select_textobject('@class.outer', 'textobjects')
      end, { desc = 'Select outer class' })

      local swap = require 'nvim-treesitter-textobjects.swap'
      vim.keymap.set('n', '<leader>a', function()
        swap.swap_next '@parameter.inner'
      end, { desc = 'Swap next parameter' })
      vim.keymap.set('n', '<leader>A', function()
        swap.swap_previous '@parameter.inner'
      end, { desc = 'Swap previous parameter' })
    end,
  },
}
