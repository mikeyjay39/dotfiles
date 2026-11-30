return {
	"3rd/diagram.nvim",
	ft = { "markdown", "octo" },
	dependencies = {
		{
			"3rd/image.nvim",
			-- The rockspec builds the magick rock, which only the magick_rock processor needs.
			build = false,
			opts = {
				backend = "kitty", -- Ghostty speaks the kitty graphics protocol
				processor = "magick_cli",
				integrations = {}, -- only diagram.nvim draws images; keep markdown image previews off
				scale_factor = 1.5,
				-- The default of 50 caps tall diagrams at half the window, whatever the scale_factor.
				max_height_window_percentage = 80,
				max_width_window_percentage = 100,
			},
		},
	},
	-- A function, so the integration module is required after the plugin loads.
	opts = function()
		local markdown = require("diagram.integrations.markdown")
		-- Octo PR buffers hold GitHub markdown under their own filetype.
		local octo = vim.tbl_extend("force", markdown, { id = "octo", filetypes = { "octo" } })
		return {
			integrations = { markdown, octo },
			renderer_options = {
				mermaid = { theme = "dark", background = "transparent" },
			},
		}
	end,
	keys = {
		{
			"<leader>dv",
			function()
				require("diagram").show_diagram_hover()
			end,
			ft = { "markdown", "octo" },
			desc = "[D]iagram [V]iew in new tab",
		},
	},
}
