return {
	"3rd/diagram.nvim",
	ft = { "markdown" },
	dependencies = {
		{
			"3rd/image.nvim",
			-- The rockspec builds the magick rock, which only the magick_rock processor needs.
			build = false,
			opts = {
				backend = "kitty", -- Ghostty speaks the kitty graphics protocol
				processor = "magick_cli",
				integrations = {}, -- only diagram.nvim draws images; keep markdown image previews off
			},
		},
	},
	-- A function, so the integration module is required after the plugin loads.
	opts = function()
		return {
			integrations = { require("diagram.integrations.markdown") },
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
			ft = "markdown",
			desc = "[D]iagram [V]iew in new tab",
		},
	},
}
