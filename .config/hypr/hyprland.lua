-- Hyprland 0.55+ Lua config migrated from hyprland.conf.
-- Legacy hyprland.conf is intentionally kept as rollback fallback.

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

----------------
---- MONITORS ---
----------------
-- Auto-select monitor layout by connected panel descriptions.
-- Capture unknown sets with: ~/.scripts/hypr-monitor-info.sh

local LAPTOP_OUTPUT = "eDP-1"

local function getExternalMonitors()
	local externals = {}
	for _, monitor in ipairs(hl.get_monitors()) do
		if monitor.name ~= LAPTOP_OUTPUT then
			externals[#externals + 1] = monitor
		end
	end
	return externals
end

local function countDescriptionMatches(externals, patterns)
	local score = 0
	for _, monitor in ipairs(externals) do
		for _, pattern in ipairs(patterns) do
			if monitor.description:find(pattern, 1, true) then
				score = score + 1
				break
			end
		end
	end
	return score
end

-- Map workspaces across monitors left-to-right by modulo:
-- workspace n -> monitors[((n - 1) % #monitors) + 1]
-- With 3 monitors: 1,4,7,10 -> mon1; 2,5,8,11 -> mon2; 3,6,9,12 -> mon3.
local function applyWorkspaceRules(monitors)
	local n = #monitors
	if n == 0 then
		return
	end
	for workspace = 1, 12 do
		local index = ((workspace - 1) % n) + 1
		local rule = {
			workspace = tostring(workspace),
			monitor = monitors[index],
		}
		if workspace <= n then
			rule.default = true
		end
		if workspace <= 3 then
			rule.layout = "tabbed"
		end
		hl.workspace_rule(rule)
	end
end

local function positionX(position)
	return tonumber(position:match("^(-?%d+)x")) or 0
end

local function applyLayout(specs)
	for _, spec in ipairs(specs) do
		hl.monitor(spec)
	end
	local ordered = {}
	for _, spec in ipairs(specs) do
		ordered[#ordered + 1] = spec
	end
	table.sort(ordered, function(a, b)
		return positionX(a.position) < positionX(b.position)
	end)
	local names = {}
	for _, spec in ipairs(ordered) do
		names[#names + 1] = spec.output
	end
	applyWorkspaceRules(names)
end

-- Keep the leftmost monitor at x = 0. awww does not draw on a monitor left of x = 0.
local function applySamsungLayout()
	applyLayout({
		{ output = "DP-1", mode = "1920x1200@59", position = "0x0", scale = 1 },
		{ output = "DP-2", mode = "1920x1200@59", position = "1920x0", scale = 1 },
		{ output = LAPTOP_OUTPUT, mode = "1920x1080@60", position = "3840x0", scale = 1 },
	})
end

local function applyAsusLayout()
	applyLayout({
		{ output = LAPTOP_OUTPUT, mode = "1920x1080@60", position = "0x0", scale = 1 },
		{ output = "DP-1", mode = "1920x1080@59", position = "1920x0", scale = 1 },
		{ output = "DP-2", mode = "1920x1080@59", position = "3840x0", scale = 1 },
	})
end

local function applyHpLayout()
	applyLayout({
		{ output = "DP-7", mode = "1920x1080@59", position = "0x0", scale = 1 },
		{ output = "DP-1", mode = "1920x1080@59", position = "1920x0", scale = 1 },
		{ output = LAPTOP_OUTPUT, mode = "1920x1080@60", position = "3840x0", scale = 1 },
	})
end

local function applyLaptopOnlyLayout()
	applyLayout({
		{ output = LAPTOP_OUTPUT, mode = "1920x1080@60", position = "0x0", scale = 1 },
	})
end

-- Capture descriptions per dock with: ~/.scripts/hypr-monitor-info.sh
-- Paste the suggested lua entries below (skip eDP-1 / laptop panel).
--
-- HP set: auto-detected via DP-7 port. Add hpDescriptionPatterns only if
-- you need a backup match when port names change.
--
-- ASUS set: unique description substrings from hypr-monitor-info.sh.
local asusDescriptionPatterns = {
	"ASUS VE278",
	"DELL E248WFP",
}

local hpDescriptionPatterns = {
	-- "HP Inc ...",
}

local profiles = {
	{
		id = "samsung",
		match = function(externals)
			return countDescriptionMatches(externals, { "Samsung Electric Company SyncMaster" })
		end,
		apply = applySamsungLayout,
	},
	{
		id = "asus",
		match = function(externals)
			if #asusDescriptionPatterns == 0 then
				return 0
			end
			return countDescriptionMatches(externals, asusDescriptionPatterns)
		end,
		apply = applyAsusLayout,
	},
	{
		id = "hp",
		match = function(externals)
			for _, monitor in ipairs(externals) do
				if monitor.name == "DP-7" then
					return 100
				end
			end
			if #hpDescriptionPatterns == 0 then
				return 0
			end
			return countDescriptionMatches(externals, hpDescriptionPatterns)
		end,
		apply = applyHpLayout,
	},
	{
		id = "laptop",
		match = function(externals)
			return #externals == 0 and 1 or 0
		end,
		apply = applyLaptopOnlyLayout,
	},
	-- Low-score fallback: keep current positions, still apply modulo workspace rules.
	{
		id = "generic",
		match = function(externals)
			return #externals
		end,
		apply = function()
			local current = hl.get_monitors()
			table.sort(current, function(a, b)
				return a.x < b.x
			end)
			local names = {}
			for _, monitor in ipairs(current) do
				names[#names + 1] = monitor.name
			end
			applyWorkspaceRules(names)
		end,
	},
}

local lastAppliedProfileKey = nil

local function profileKey(profileId, externals)
	local parts = { profileId }
	for _, monitor in ipairs(externals) do
		parts[#parts + 1] = monitor.name .. ":" .. monitor.description
	end
	return table.concat(parts, "|")
end

local function applyBestMonitorProfile()
	local externals = getExternalMonitors()
	local bestProfile = nil
	local bestScore = 0

	for _, profile in ipairs(profiles) do
		local score = profile.match(externals)
		if score > bestScore then
			bestScore = score
			bestProfile = profile
		end
	end

	if not bestProfile then
		return
	end

	local key = profileKey(bestProfile.id, externals)
	if key == lastAppliedProfileKey then
		return
	end
	lastAppliedProfileKey = key
	bestProfile.apply()
end

hl.on("monitor.added", applyBestMonitorProfile)
hl.on("monitor.removed", applyBestMonitorProfile)
applyBestMonitorProfile()

---------------------
---- MY PROGRAMS ----
---------------------
local terminal = "ghostty"
local fileManager = "dolphin"
local menu = "wofi --show drun"
local browser = "brave"
local mainMod = "SUPER"

-------------------
---- AUTOSTART ----
-------------------
hl.on("hyprland.start", function()
	hl.exec_cmd("waybar")
	hl.exec_cmd("hypridle")
	hl.exec_cmd("nm-applet --indicator")
	-- Mirror Hyprland's runtime log into ~/.local/state/hyprland/logs/.
	hl.exec_cmd("~/.scripts/hypr-durable-log.sh")
	-- Start the daemon, then set the image after the daemon answers.
	hl.exec_cmd([[sh -c 'awww-daemon &
pid=$!
i=0
while [ "$i" -lt 50 ]; do
	awww query >/dev/null 2>&1 && break
	i=$((i + 1))
	sleep 0.1
done
awww img "$HOME/.config/hypr/modules/wallpaper/bible.gif"
wait "$pid"']])
	hl.exec_cmd('sh -c "sleep 2 && wpctl set-volume @DEFAULT_AUDIO_SINK@ 30%"')
	hl.exec_cmd("blueman-applet")
end)

-----------------------
---- PERMISSIONS ------
-----------------------
hl.config({
	ecosystem = {
		no_update_news = true,
	},
})

-----------------------
---- LOOK AND FEEL ----
-----------------------
hl.config({
	-- Keep logs for crash triage. Runtime log dies with the session.
	-- stdout also goes to the journal. A mirror script copies the file log.
	debug = {
		disable_logs = false,
		enable_stdout_logs = true,
	},
	general = {
		gaps_in = 2,
		gaps_out = 2,
		border_size = 2,
		col = {
			active_border = { colors = { "rgba(00ffffee)", "rgba(00ccffee)" }, angle = 45 },
			inactive_border = "rgba(595959aa)",
		},
		resize_on_border = false,
		allow_tearing = false,
		layout = "tabbed",
	},
	-- Group borders: #7aa2f7 = tmux fg=blue / TokyoNight Night palette 4
	group = {
		col = {
			border_active = "rgba(7aa2f7ee)",
			border_inactive = "rgba(595959aa)",
			border_locked_active = "rgba(7aa2f7ee)",
			border_locked_inactive = "rgba(595959aa)",
		},
		groupbar = {
			col = {
				active = "rgba(7aa2f7ee)",
				inactive = "rgba(595959aa)",
				locked_active = "rgba(7aa2f7ee)",
				locked_inactive = "rgba(595959aa)",
			},
		},
	},
	decoration = {
		rounding = 10,
		rounding_power = 2,
		active_opacity = 0.90,
		inactive_opacity = 0.80,
		dim_inactive = true,
		dim_strength = 0.10,
		shadow = {
			enabled = true,
			range = 3,
			render_power = 3,
			color = "rgba(1a1a1aee)",
		},
		blur = {
			enabled = true,
			size = 3,
			passes = 1,
			vibrancy = 0.1696,
		},
	},
	animations = {
		enabled = true,
	},
	dwindle = {
		preserve_split = true,
	},
	master = {
		new_status = "master",
	},
	misc = {
		force_default_wallpaper = 0,
		disable_hyprland_logo = true,
		disable_splash_rendering = true,
	},
	input = {
		kb_layout = "us,hu",
		kb_variant = "",
		kb_model = "",
		kb_options = "grp:alt_space_toggle",
		kb_rules = "",
		follow_mouse = 1,
		sensitivity = 0,
		touchpad = {
			natural_scroll = false,
		},
	},
})

hl.device({
	name = "epic-mouse-v1",
	sensitivity = -0.5,
})

hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1.0 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })
hl.curve("mycurve", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.0 } } })

hl.animation({ leaf = "windowsIn", enabled = true, speed = 9, bezier = "mycurve", style = "slide top" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 9, bezier = "mycurve", style = "slide bottom" })
hl.animation({ leaf = "global", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers", enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 4, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.5, bezier = "linear", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 7, bezier = "easeOutQuint", style = "slidefade" })

---------------------
---- KEYBINDINGS ----
---------------------
hl.bind(mainMod .. " + return", hl.dsp.exec_cmd(terminal), { description = "Open terminal" })
-- Dell Inspiron: F1 is Mute when Fn lock is media-first. Bind both.
hl.bind(mainMod .. " + F1", hl.dsp.exec_cmd(terminal), { description = "Open terminal" })
hl.bind(mainMod .. " + XF86AudioMute", hl.dsp.exec_cmd(terminal), { description = "Open terminal" })
hl.bind(mainMod .. " + Z", hl.dsp.window.fullscreen({ action = "toggle" }), { description = "Toggle fullscreen" })
hl.bind(mainMod .. " + Q", hl.dsp.window.close(), { description = "Close window" })
hl.bind("CTRL + M", hl.dsp.exec_cmd("wl-kbptr -o modes=tile,click"), { description = "Click with keyboard" })
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("wl-kbptr -o modes=tile,bisect,click"), { description = "Click with keyboard (bisect)" })
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager), { description = "Open file manager" })
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }), { description = "Toggle floating" })
hl.bind(mainMod .. " + space", hl.dsp.exec_cmd(menu), { description = "Open app launcher" })
hl.bind(mainMod .. " + escape", hl.dsp.exec_cmd(menu), { description = "Open app launcher" })
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo(), { description = "Toggle pseudo-tiling" })
hl.bind("CTRL + ALT + DELETE", hl.dsp.exec_cmd("~/.config/wofi/powermenu.sh"), { description = "Open power menu" })
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd(browser), { description = "Open browser" })
hl.bind("SUPER + D", hl.dsp.exec_cmd("makoctl dismiss"), { description = "Dismiss notification" })
hl.bind("PRINT", hl.dsp.exec_cmd("hyprshot -m region --clipboard-only"), { description = "Screenshot region to clipboard" })
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd("~/.scripts/toggle-theme.sh"), { description = "Toggle light/dark theme" })

hl.bind(mainMod .. " + h", hl.dsp.focus({ direction = "l" }), { description = "Focus left" })
hl.bind(mainMod .. " + l", hl.dsp.focus({ direction = "r" }), { description = "Focus right" })
hl.bind(mainMod .. " + k", hl.dsp.focus({ direction = "u" }), { description = "Focus up" })
hl.bind(mainMod .. " + j", hl.dsp.focus({ direction = "d" }), { description = "Focus down" })

hl.bind(mainMod .. " + left", hl.dsp.window.swap({ direction = "l" }), { description = "Swap with left window" })
hl.bind(mainMod .. " + right", hl.dsp.window.swap({ direction = "r" }), { description = "Swap with right window" })
hl.bind(mainMod .. " + up", hl.dsp.window.swap({ direction = "u" }), { description = "Swap with upper window" })
hl.bind(mainMod .. " + down", hl.dsp.window.swap({ direction = "d" }), { description = "Swap with lower window" })

-- move mouse with ydotool
local accel_script = "~/.config/hypr/mouse_accel.sh"
hl.bind("ALT + h", hl.dsp.exec_cmd("ydotool mousemove -x -$(" .. accel_script .. ") -y 0"), { repeating = true, description = "Move mouse left" })
hl.bind("ALT + l", hl.dsp.exec_cmd("ydotool mousemove -x $(" .. accel_script .. ") -y 0"), { repeating = true, description = "Move mouse right" })
hl.bind("ALT + k", hl.dsp.exec_cmd("ydotool mousemove -x -0 -y -$(" .. accel_script .. ")"), { repeating = true, description = "Move mouse up" })
hl.bind("ALT + j", hl.dsp.exec_cmd("ydotool mousemove -x -0 -y $(" .. accel_script .. ")"), { repeating = true, description = "Move mouse down" })

-- Scroll Down
hl.bind("ALT + u", hl.dsp.exec_cmd("sh -c 'ydotool mousemove -w -- 0 3'"), { repeating = true, description = "Scroll down" })

-- Scroll Up
hl.bind("ALT + d", hl.dsp.exec_cmd("sh -c 'ydotool mousemove -w -- 0 -3'"), { repeating = true, description = "Scroll up" })

-- mouse left click
hl.bind("ALT + return", hl.dsp.exec_cmd("ydotool click 0xC0"), { repeating = true, description = "Left click" })
-- mouse right click
hl.bind("ALT + SHIFT + return", hl.dsp.exec_cmd("ydotool click 0xC1"), { repeating = true, description = "Right click" })
hl.bind(
	"ALT + h + j",
	hl.dsp.exec_cmd("ydotool mousemove -x -$(" .. accel_script .. ") -y $(" .. accel_script .. ")"),
	{ repeating = true, description = "Move mouse down-left" }
)
hl.bind(
	"ALT + h + k",
	hl.dsp.exec_cmd("ydotool mousemove -x -$(" .. accel_script .. ") -y -$(" .. accel_script .. ")"),
	{ repeating = true, description = "Move mouse up-left" }
)
hl.bind(
	"ALT + l + j",
	hl.dsp.exec_cmd("ydotool mousemove -x $(" .. accel_script .. ") -y $(" .. accel_script .. ")"),
	{ repeating = true, description = "Move mouse down-right" }
)
hl.bind(
	"ALT + l + k",
	hl.dsp.exec_cmd("ydotool mousemove -x $(" .. accel_script .. ") -y -$(" .. accel_script .. ")"),
	{ repeating = true, description = "Move mouse up-right" }
)

-- toggle between vertical and horizontal split
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.layout("togglesplit"), { description = "Toggle split direction" })

for i = 1, 10 do
	local key = i % 10
	hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }), { description = "Go to workspace " .. i })
	hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), { description = "Move window to workspace " .. i })
end

hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"), { description = "Toggle scratchpad" })
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }), { description = "Move window to scratchpad" })

hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), { description = "Next workspace" })
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }), { description = "Previous workspace" })
hl.bind("ALT + SHIFT + tab", hl.dsp.focus({ workspace = "e+1" }), { description = "Next workspace" })
hl.bind("ALT + tab", hl.dsp.focus({ workspace = "e-1" }), { description = "Previous workspace" })

hl.bind(mainMod .. " + G", hl.dsp.group.toggle(), { description = "Toggle group" })
hl.bind(mainMod .. " + SHIFT + G", hl.dsp.window.move({ out_of_group = true }), { description = "Move window out of group" })
hl.bind(mainMod .. " + SHIFT + H", hl.dsp.window.move({ into_group = "l" }), { description = "Move window into group on the left" })
hl.bind(mainMod .. " + SHIFT + J", hl.dsp.window.move({ into_group = "d" }), { description = "Move window into group below" })
hl.bind(mainMod .. " + SHIFT + K", hl.dsp.window.move({ into_group = "u" }), { description = "Move window into group above" })
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.window.move({ into_group = "r" }), { description = "Move window into group on the right" })
hl.bind(mainMod .. " + SHIFT + tab", hl.dsp.group.prev(), { description = "Previous window in group" })
hl.bind(mainMod .. " + tab", hl.dsp.group.next(), { description = "Next window in group" })

hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Drag window" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Resize window" })

hl.bind(
	"XF86AudioRaiseVolume",
	hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
	{ locked = true, repeating = true, description = "Volume up" }
)
hl.bind(
	"XF86AudioLowerVolume",
	hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
	{ locked = true, repeating = true, description = "Volume down" }
)
hl.bind(
	"XF86AudioMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
	{ locked = true, repeating = true, description = "Toggle speaker mute" }
)
hl.bind(
	"XF86AudioMicMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
	{ locked = true, repeating = true, description = "Toggle microphone mute" }
)
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"), { locked = true, repeating = true, description = "Brightness up" })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"), { locked = true, repeating = true, description = "Brightness down" })

hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true, description = "Next track" })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "Play/pause" })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "Play/pause" })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true, description = "Previous track" })

-------------------------------------
---- TMUX-STYLE PREFIX (SUPER TAP) ----
-------------------------------------
-- Tap SUPER alone, then press one key. The keys follow the tmux defaults.
-- tmux window = Hyprland workspace. tmux pane = Hyprland window.
-- Recovery if stuck: hyprctl dispatch 'hl.dsp.submap("reset")'
local PREFIX_SUBMAP = "prefix"
local RESIZE_STEP = 20
local RESIZE_SUBMAP = "resize"
local resizeDirections = {
	{ key = "left", x = -RESIZE_STEP, y = 0 },
	{ key = "right", x = RESIZE_STEP, y = 0 },
	{ key = "up", x = 0, y = -RESIZE_STEP },
	{ key = "down", x = 0, y = RESIZE_STEP },
}
local windowFinder = "~/.scripts/hypr-window-finder.sh"
local moveWindowPrompt = "~/.scripts/hypr-move-window-prompt.sh"
local keybindList = "~/.scripts/hypr-keybind-list.sh"
local renameWorkspacePrompt = "~/.scripts/hypr-rename-workspace-prompt.sh"

-- Hyprland has no "new workspace" dispatcher. Focus the first empty workspace, then open a terminal.
local function newWorkspaceWithTerminal()
	hl.dispatch(hl.dsp.focus({ workspace = "empty" }))
	hl.dispatch(hl.dsp.exec_cmd(terminal))
end

-- dwindle has no "equalize" message. splitratio acts on the split of the active window,
-- so set it for each tiled window, then focus the first window again.
local function evenOutSplits()
	local activeWindow = hl.get_active_window()
	if not activeWindow then
		return
	end
	for _, window in ipairs(hl.get_active_workspace():get_windows()) do
		if not window.floating then
			hl.dispatch(hl.dsp.focus({ window = "address:" .. window.address }))
			hl.dispatch(hl.dsp.layout("splitratio 1 exact"))
		end
	end
	hl.dispatch(hl.dsp.focus({ window = "address:" .. activeWindow.address }))
end

local function bindDigitsToWorkspaces()
	for i = 1, 10 do
		hl.bind(tostring(i % 10), hl.dsp.focus({ workspace = i }), { description = "Go to workspace " .. i })
	end
end

local function resizeActiveWindow(direction)
	return hl.dsp.window.resize({ x = direction.x, y = direction.y, relative = true })
end

-- tmux repeats CTRL + arrow without the prefix. The first press resizes, then enters the resize mode.
local function bindResizeEntryKeys()
	for _, direction in ipairs(resizeDirections) do
		hl.bind("CTRL + " .. direction.key, function()
			hl.dispatch(resizeActiveWindow(direction))
			hl.dispatch(hl.dsp.submap(RESIZE_SUBMAP))
		end, { description = "Resize " .. direction.key .. " and enter resize mode" })
	end
end

local function bindResizeModeKeys()
	for _, direction in ipairs(resizeDirections) do
		local options = { repeating = true, description = "Resize " .. direction.key }
		hl.bind(direction.key, resizeActiveWindow(direction), options)
		hl.bind("CTRL + " .. direction.key, resizeActiveWindow(direction), options)
	end
end

local function bindPaneKeys()
	hl.bind("o", hl.dsp.window.cycle_next(), { description = "Next window" })
	hl.bind("semicolon", hl.dsp.focus({ last = true }), { description = "Last window" })
	hl.bind("x", hl.dsp.window.close(), { description = "Close window" })
	hl.bind("z", hl.dsp.window.fullscreen({ action = "toggle" }), { description = "Toggle fullscreen" })
	-- tmux Space is next-layout. With two panes it flips the split, the same as dwindle togglesplit.
	hl.bind("space", hl.dsp.layout("togglesplit"), { description = "Toggle split direction" })
	hl.bind("SHIFT + bracketleft", hl.dsp.window.swap({ prev = true }), { description = "Swap with previous window" })
	hl.bind("SHIFT + bracketright", hl.dsp.window.swap({ next = true }), { description = "Swap with next window" })
	hl.bind("left", hl.dsp.focus({ direction = "l" }), { description = "Focus left" })
	hl.bind("right", hl.dsp.focus({ direction = "r" }), { description = "Focus right" })
	hl.bind("up", hl.dsp.focus({ direction = "u" }), { description = "Focus up" })
	hl.bind("down", hl.dsp.focus({ direction = "d" }), { description = "Focus down" })
	-- tmux "E" is select-layout -E (spread panes evenly).
	hl.bind("SHIFT + e", evenOutSplits, { description = "Even out splits" })
	-- "!" is SHIFT + 1. tmux break-pane moves a pane to its own window.
	hl.bind("SHIFT + 1", hl.dsp.window.move({ workspace = "empty", follow = true }), { description = "Move window to an empty workspace" })
end

local function bindWindowKeys()
	hl.bind("c", newWorkspaceWithTerminal, { description = "New workspace with terminal" })
	hl.bind("n", hl.dsp.focus({ workspace = "e+1" }), { description = "Next workspace" })
	hl.bind("p", hl.dsp.focus({ workspace = "e-1" }), { description = "Previous workspace" })
	hl.bind("l", hl.dsp.focus({ workspace = "previous" }), { description = "Last workspace" })
	-- tmux uses "w" for choose-tree. The user chose Tab.
	hl.bind("Tab", hl.dsp.exec_cmd(windowFinder), { description = "Find window" })
	-- tmux "." is move-window: it prompts for the target index.
	hl.bind("period", hl.dsp.exec_cmd(moveWindowPrompt), { description = "Move window to a workspace" })
	-- tmux "?" is list-keys. "?" is SHIFT + slash.
	hl.bind("SHIFT + slash", hl.dsp.exec_cmd(keybindList), { description = "List keybinds" })
	-- tmux "$" is rename-session. "$" is SHIFT + 4.
	hl.bind("SHIFT + 4", hl.dsp.exec_cmd(renameWorkspacePrompt), { description = "Rename workspace" })
	bindDigitsToWorkspaces()
end

-- The submap resets after one action, like a single tmux prefix key.
-- Escape and a second SUPER tap cancel. The catchall cancels on any other key.
-- Bind the catchall last so the specific binds above take priority.
hl.bind(mainMod .. " + SUPER_L", hl.dsp.submap(PREFIX_SUBMAP), { release = true, description = "Enter prefix" })
hl.define_submap(PREFIX_SUBMAP, "reset", function()
	bindWindowKeys()
	bindPaneKeys()
	bindResizeEntryKeys()
	hl.bind("Escape", hl.dsp.submap("reset"), { description = "Cancel prefix" })
	hl.bind(mainMod .. " + SUPER_L", hl.dsp.submap("reset"), { release = true, description = "Cancel prefix" })
	hl.bind("catchall", hl.dsp.submap("reset"), { description = "Cancel prefix (any other key)" })
end)

-- The resize mode has no automatic reset. Escape or a SUPER tap ends it.
-- Do not add a catchall: it also runs for the arrow keys, which ends the mode.
hl.define_submap(RESIZE_SUBMAP, function()
	bindResizeModeKeys()
	hl.bind("Escape", hl.dsp.submap("reset"), { description = "Exit resize mode" })
	hl.bind(mainMod .. " + SUPER_L", hl.dsp.submap("reset"), { release = true, description = "Exit resize mode" })
end)
