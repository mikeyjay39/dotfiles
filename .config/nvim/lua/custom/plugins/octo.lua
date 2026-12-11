--- Returns the repo-relative path and line of the file under the cursor in an Octo buffer:
--- a review diff split, the review's changed-files panel, or a review thread in a PR buffer.
local function octo_file_at_cursor()
	local utils = require("octo.utils")
	local bufnr = vim.api.nvim_get_current_buf()

	if utils.in_diff_window(bufnr) then
		local _, path = utils.get_split_and_path(bufnr)
		return path, vim.api.nvim_win_get_cursor(0)[1]
	end

	local octo_buffer = _G.octo_buffers and _G.octo_buffers[bufnr]
	if octo_buffer and octo_buffer:isPullRequest() then
		local thread = octo_buffer:get_thread_at_cursor()
		if thread then
			return thread.path, thread.line
		end
		return nil
	end

	local layout = require("octo.reviews").get_current_layout()
	local file = layout and layout:get_current_file()
	return file and file.path, 1
end

--- Replaces Octo's `goto_file` action. Octo's version opens the file with `:e` in the diff window,
--- which breaks the review layout; this one opens it in a new tab, as diffview.nvim does.
local function goto_file_in_tab()
	local path, line = octo_file_at_cursor()
	if not path then
		vim.notify("Octo: no file under the cursor", vim.log.levels.WARN)
		return
	end

	local git_root = vim.fn.systemlist("git rev-parse --show-toplevel")[1]
	if vim.v.shell_error ~= 0 then
		vim.notify("Octo: the current directory is not in a git repository", vim.log.levels.ERROR)
		return
	end
	local full_path = git_root .. "/" .. path
	if not vim.uv.fs_stat(full_path) then
		vim.notify("Octo: " .. path .. " is not in the local checkout", vim.log.levels.ERROR)
		return
	end

	vim.cmd.tabedit(vim.fn.fnameescape(full_path))
	local last_line = vim.api.nvim_buf_line_count(0)
	vim.api.nvim_win_set_cursor(0, { math.max(1, math.min(line or 1, last_line)), 0 })
end

--- Turns on line wrap in Octo's review diff windows. Octo has no option for it, and `:diffthis`
--- turns `wrap` off after Octo applies its window options. A global `diffopt+=followwrap` would
--- also change other diff tools, so this sets `wrap` only after Octo shows each diff.
local function wrap_review_diffs()
	local FileEntry = require("octo.reviews.file-entry").FileEntry
	local show_diff = FileEntry.show_diff
	FileEntry.show_diff = function(self, ...)
		show_diff(self, ...)
		for _, bufid in ipairs({ self.left_bufid, self.right_bufid }) do
			for _, winid in ipairs(vim.fn.win_findbuf(bufid)) do
				vim.wo[winid].wrap = true
			end
		end
	end
end

return {
	{
		"pwntester/octo.nvim",
		cmd = "Octo",
		opts = {
			-- or "telescope" or "snacks" or "default"
			picker = "fzf-lua",
			-- bare Octo command opens picker of commands
			enable_builtin = true,
			mappings = {
				file_panel = {
					goto_file = { lhs = "gf", desc = "open file in new tab" },
				},
				submit_win = {
					-- <C-m> is taken by my own mapping
					comment_review = { lhs = "<C-s>", desc = "comment review", mode = { "n" } },
				},
			},
		},
		config = function(_, opts)
			require("octo").setup(opts)
			-- render-markdown.nvim and diagram.nvim read the treesitter markdown tree, which Octo buffers do not get by default.
			vim.treesitter.language.register("markdown", "octo")
			-- Octo looks up each action in this table when it maps a buffer, so this changes its `gf`.
			require("octo.mappings").goto_file = goto_file_in_tab
			wrap_review_diffs()
		end,
		keys = {
			{
				"<leader>oi",
				"<CMD>Octo issue list<CR>",
				desc = "List GitHub Issues",
			},
			{
				"<leader>op",
				"<CMD>Octo pr list<CR>",
				desc = "List GitHub PullRequests",
			},
			{
				"<leader>or",
				"<CMD>Octo review<CR>",
				desc = "Review GitHub PullRequest",
			},
			{
				"<leader>ou",
				"<CMD>Octo pr url<CR>",
				desc = "Copy GitHub PullRequest URL",
			},
			{
				"<leader>oc",
				"<CMD>Octo comment add<CR>",
				desc = "Leave PR comment",
			},
			{
				"<leader>od",
				"<CMD>Octo discussion list<CR>",
				desc = "List GitHub Discussions",
			},
			{
				"<leader>on",
				"<CMD>Octo notification list<CR>",
				desc = "List GitHub Notifications",
			},
			{
				"<leader>os",
				function()
					require("octo.utils").create_base_search_command({ include_current_repo = true })
				end,
				desc = "Search GitHub",
			},
		},
		dependencies = {
			"nvim-lua/plenary.nvim",
			"ibhagwan/fzf-lua",
			-- OR "nvim-telescope/telescope.nvim",
			-- OR "folke/snacks.nvim",
			"nvim-tree/nvim-web-devicons", -- optional if file_panel.icons is a function
		},
	},
}
