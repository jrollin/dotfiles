-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here
--
-- use `vim.keymap.set` instead
--

local lazymap = LazyVim.safe_keymap_set

lazymap("n", "<S-Tab>", "<cmd>bprevious<cr>", { desc = "Prev buffer" })
lazymap("n", "<Tab>", "<cmd>bnext<cr>", { desc = "Next buffer" })

-- azerty workaround
-- lazymap("n", "<A-h>", "[", { desc = "Prev alias [" })
-- lazymap("n", "<A-m>", "]", { desc = "Next alias ]" })

local map = vim.keymap.set

-- cmd+s to save, mirrors <C-s> behavior from LazyVim (requires terminal to forward the keycode)
map({ "i", "x", "n", "s" }, "<D-s>", "<cmd>w<cr><esc>", { desc = "Save file" })

map("n", "<C-x>", function()
  Snacks.bufdelete()
end, { desc = "Delete Buffer" })

-- key combination (<C-\><C-n>) switches the terminal from terminal mode back to normal mode,
-- so we need to disable it
-- map("t", "jk", "<C-\\><C-n>", { desc = "Terminal normal mode" })

-- call custom script to scrap url
vim.keymap.set(
  { "n", "v" },
  "<leader>S",
  "<CMD>execute 'r! scrapr  -u '.shellescape(@+, 1) <CR>",
  { desc = "Retrieve url infos" }
)

-- same URL resolution as gx (markdown link target from anywhere on the link); private API, may change
map("n", "gY", function()
  local url = vim.ui._get_urls()[1]
  vim.fn.setreg("+", url)
  vim.notify("Copied: " .. url)
end, { desc = "Copy link target under cursor" })
