return {
	{
		"folke/trouble.nvim",
		cmd = "Trouble",
		dependencies = { "nvim-tree/nvim-web-devicons" },
		opts = {
			win = { position = "left", size = 60 }, -- columns; a plain number, a {width=} table breaks for "left" in trouble's size logic
			modes = { symbols = { win = { position = "left" } } }, -- symbols defaults to right
		},
		keys = {
			{ "<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", desc = "Diagnostics (project)" },
			{ "<leader>xb", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>", desc = "Diagnostics (buffer)" },
			{ "<leader>xs", "<cmd>Trouble symbols toggle focus=false<cr>", desc = "Symbols" },
			{ "<leader>xr", "<cmd>Trouble lsp_references toggle focus=true<cr>", desc = "LSP references" },
			{ "<leader>xl", "<cmd>Trouble lsp toggle focus=false<cr>", desc = "LSP definitions / references" },
			{ "<leader>xt", "<cmd>Trouble todo toggle<cr>", desc = "Todo" },
			{ "<leader>xq", "<cmd>Trouble qflist toggle<cr>", desc = "Quickfix list" },
			{ "<leader>xL", "<cmd>Trouble loclist toggle<cr>", desc = "Location list" },
			{ "[x", function() require("trouble").prev({ skip_groups = true, jump = true }) end, desc = "Previous trouble item" },
			{ "]x", function() require("trouble").next({ skip_groups = true, jump = true }) end, desc = "Next trouble item" },
		},
	},
}
