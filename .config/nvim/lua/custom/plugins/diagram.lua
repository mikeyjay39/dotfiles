return {
	"3rd/diagram.nvim",
	ft = { "markdown", "octo" },
	dependencies = {
		{
			"3rd/image.nvim",
			-- The rockspec builds the magick rock, which only the magick_rock processor needs.
			build = false,
			config = function(_, opts)
				require("image").setup(opts)
				if not vim.uv.fs_stat("/.dockerenv") then
					return
				end
				-- The terminal runs on the Docker host, so it cannot read image files in the container.
				-- image.nvim sends the image bytes only for SSH. Its kitty backend reads SSH_TTY one
				-- time, when it loads, so load it here while the variable is set.
				local ssh_tty = vim.env.SSH_TTY
				vim.env.SSH_TTY = ssh_tty or "docker"
				require("image/backends/kitty")
				vim.env.SSH_TTY = ssh_tty
			end,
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
		-- Docker's seccomp profile blocks the namespaces that the Chromium sandbox needs.
		-- Disable the sandbox only in a container.
		local mmdc_args = vim.uv.fs_stat("/.dockerenv")
				and { "-p", vim.fn.stdpath("config") .. "/puppeteer-docker.json" }
			or nil
		return {
			integrations = { markdown, octo },
			renderer_options = {
				mermaid = { theme = "dark", background = "transparent", cli_args = mmdc_args },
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
