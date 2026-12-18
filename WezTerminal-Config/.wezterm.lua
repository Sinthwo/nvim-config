local wezterm = require("wezterm")
local config = wezterm.config_builder()
local act = wezterm.action

-- =========================================================
-- Paths
-- =========================================================

local function env(name)
  local value = os.getenv(name)
  return value and value ~= "" and value or nil
end

-- Set WEZTERM_APPEARANCE=classic before starting WezTerm for the retro preset.
local classic_appearance = env("WEZTERM_APPEARANCE") == "classic"

local function join_path(...)
  return table.concat({ ... }, "/"):gsub("\\", "/")
end

local function expand_home(path)
  if path == "~" then
    return wezterm.home_dir
  end
  if path:match("^~[/\\]") then
    return join_path(wezterm.home_dir, path:sub(3))
  end
  return path:gsub("\\", "/")
end

-- Use the coding profile by default; allow an explicit app-name override.
local config_home = env("XDG_CONFIG_HOME")
  or env("LOCALAPPDATA")
  or join_path(wezterm.home_dir, "AppData", "Local")
local nvim_config_dir = expand_home(join_path(config_home, env("NVIM_APPNAME") or "nvim-code"))
local backgrounds_dir = expand_home(env("NVIM_BACKGROUND_DIR")
  or join_path(nvim_config_dir, "backgrounds"))
local selected_file = join_path(backgrounds_dir, "selected-background.txt")

-- =========================================================
-- Helpers
-- =========================================================

local function file_exists(path)
  if not path or path == "" then
    return false
  end

  local file = io.open(path, "rb")

  if file then
    file:close()
    return true
  end

  return false
end

local validate_wallpaper
local validation_helper = join_path(nvim_config_dir, "lua", "config", "image_validation.lua")
if file_exists(validation_helper) then
  wezterm.add_to_config_reload_watch_list(validation_helper)
  local ok, module = pcall(dofile, validation_helper)
  if ok and type(module) == "table" and type(module.validate) == "function" then
    validate_wallpaper = module.validate
  else
    wezterm.log_warn("Could not load the Neovim wallpaper validator.")
  end
end

-- Load the dashboard logo helper from the current user's Neovim directory.
local dashboard_logo
local dashboard_helper = join_path(nvim_config_dir, "wezterm_dashboard_logo.lua")
if file_exists(dashboard_helper) then
  wezterm.add_to_config_reload_watch_list(dashboard_helper)
  local ok, module = pcall(dofile, dashboard_helper)
  if ok and type(module) == "table" and type(module.setup) == "function" then
    local ready, integration = pcall(module.setup, wezterm, nvim_config_dir)
    if ready then
      dashboard_logo = integration
    else
      wezterm.log_warn("Could not initialize the Neovim dashboard logo helper.")
    end
  else
    wezterm.log_warn("Could not load the Neovim dashboard logo helper.")
  end
end

local function trim(value)
  if not value then
    return nil
  end

  return value
    :gsub("^%s+", "")
    :gsub("%s+$", "")
end

local last_background
local rejected_background
local retry_validation_at = 0

local function previous_background(current, rejected)
  if last_background ~= rejected and file_exists(last_background) then return last_background end
  -- Config reloads can retain window overrides while rebuilding this Lua state.
  if current ~= rejected and file_exists(current)
    and (not validate_wallpaper or validate_wallpaper(current)) then
    last_background = current
    return current
  end
end

local function read_selected_background(current)
  local file =
    io.open(
      selected_file,
      "r"
    )

  if not file then
    return previous_background(current)
  end

  local line, read_error = file:read("*l")
  file:close()
  if read_error then return previous_background(current) end
  local path = trim(line)

  if not path or path == "" then
    last_background, rejected_background = nil, nil
    return nil
  end

  -- Resolve relative selections while supporting older local absolute paths.
  if not path:match("^%a:[/\\]") and not path:match("^[/\\]") then
    path = join_path(backgrounds_dir, path)
  end

  if not file_exists(path) then return previous_background(current, path) end
  if path == last_background then return path end
  if validate_wallpaper then
    local now = os.time()
    if path == rejected_background and now < retry_validation_at then
      return previous_background(current, path)
    end
    local valid, err = validate_wallpaper(path)
    if not valid then
      if path ~= rejected_background then
        wezterm.log_warn("Could not use wallpaper " .. path .. ". " .. tostring(err))
      end
      rejected_background, retry_validation_at = path, now + 5
      return previous_background(current, path)
    end
  end

  last_background, rejected_background = path, nil
  return path
end

-- =========================================================
-- Automatic reload
-- =========================================================

config.automatically_reload_config =
  true

wezterm.add_to_config_reload_watch_list(
  selected_file
)

-- Re-check the selected image every second.
config.status_update_interval =
  1000

-- =========================================================
-- Appearance
-- =========================================================

config.color_scheme =
  "Tokyo Night"

if classic_appearance then
  config.colors = {
    foreground = "#d0d0d0",
    background = "#101010",
    cursor_bg = "#d0d0d0",
    cursor_fg = "#101010",
  }
end

-- Keep the terminal window opaque.
config.window_background_opacity =
  1.0

-- Use an opaque text background outside Neovim.
config.text_background_opacity =
  1.0

-- Apply wallpaper settings only while Neovim is active.

-- =========================================================
-- Font
-- =========================================================

-- Use the terminal's default font; a Nerd Font can be configured locally.
config.font_size =
  11.0

if classic_appearance then
  -- WezTerm also supplies fallback fonts for glyphs missing from these fonts.
  config.font = wezterm.font_with_fallback({ "PxPlus IBM VGA8", "Consolas" })
end

-- =========================================================
-- Window
-- =========================================================

config.window_decorations =
  "INTEGRATED_BUTTONS|RESIZE"

config.integrated_title_buttons = {
  "Hide",
  "Maximize",
  "Close",
}

config.integrated_title_button_alignment =
  "Right"

config.adjust_window_size_when_changing_font_size =
  false

config.window_padding = {
  left = 4,
  right = 4,
  top = 4,
  bottom = 4,
}

-- =========================================================
-- Tabs
-- =========================================================

config.hide_tab_bar_if_only_one_tab =
  false

config.use_fancy_tab_bar =
  false

config.tab_bar_at_bottom =
  false

config.show_new_tab_button_in_tab_bar =
  true

config.tab_max_width =
  32

-- =========================================================
-- Cursor
-- =========================================================

config.default_cursor_style =
  "BlinkingBar"

config.cursor_blink_rate =
  500

-- =========================================================
-- Scrollback
-- =========================================================

config.scrollback_lines =
  10000

-- =========================================================
-- Performance
-- =========================================================

config.front_end =
  "WebGpu"

config.max_fps =
  120

config.animation_fps =
  60

-- =========================================================
-- PowerShell
-- =========================================================

local pwsh
for directory in (env("PATH") or ""):gmatch("[^;]+") do
  local candidate = join_path(directory:gsub('^"(.*)"$', "%1"), "pwsh.exe")
  if file_exists(candidate) then
    pwsh = candidate
    break
  end
end

if not pwsh and env("ProgramFiles") then
  pwsh = join_path(env("ProgramFiles"), "PowerShell", "7", "pwsh.exe")
end

if file_exists(pwsh) then
  config.default_prog = {
    pwsh,
    "-NoLogo",
  }
end

-- =========================================================
-- Neovim-only dynamic background
-- =========================================================

local function update_nvim_background(
  window,
  pane
)
  local vars =
    pane:get_user_vars()

  local nvim_active =
    vars.NVIM_ACTIVE == "1"

  local overrides =
    window:get_config_overrides()
    or {}

  local background = not classic_appearance and nvim_active and read_selected_background(overrides.window_background_image) or nil
  local dashboard_active = dashboard_logo and dashboard_logo.visible(pane)
  local opacity = dashboard_active and 0.0 or (background and 0.72 or 1.0)

  if overrides.window_background_image ~= background
    or overrides.text_background_opacity ~= opacity
    or (not background and overrides.window_background_image_hsb ~= nil)
  then
    overrides.window_background_image = background
    overrides.window_background_image_hsb = background and {
      brightness = 0.01,
      saturation = 0.55,
      hue = 1.0,
    } or nil
    overrides.text_background_opacity = opacity
    window:set_config_overrides(overrides)
  end
end

-- =========================================================
-- Detect Neovim state changes immediately
-- =========================================================

wezterm.on(
  "user-var-changed",

  function(
    window,
    pane,
    name,
    value
  )
    if name ~= "NVIM_ACTIVE" and name ~= "NVIM_DASHBOARD" then
      return
    end

    update_nvim_background(
      window,
      pane
    )
  end
)

-- =========================================================
-- Detect selected-background.txt changes
-- =========================================================

wezterm.on(
  "update-right-status",

  function(
    window,
    pane
  )
    update_nvim_background(
      window,
      pane
    )
  end
)

-- =========================================================
-- Keybindings
-- =========================================================

config.keys = {
  -- =======================================================
  -- Ctrl+Tab
  --
  -- Inside Neovim:
  --   Ctrl+Tab       -> F13 -> next Neovim file
  --   Ctrl+Shift+Tab -> F14 -> previous Neovim file
  --
  -- Outside Neovim:
  --   Ctrl+Tab       -> next WezTerm tab
  --   Ctrl+Shift+Tab -> previous WezTerm tab
  -- =======================================================

  {
    key = "Tab",
    mods = "CTRL",

    action = wezterm.action_callback(
      function(window, pane)
        local vars =
          pane:get_user_vars()

        if vars.NVIM_ACTIVE == "1" then
          window:perform_action(
            act.SendKey({
              key = "F13",
              mods = "NONE",
            }),
            pane
          )
        else
          window:perform_action(
            act.ActivateTabRelative(1),
            pane
          )
        end
      end
    ),
  },

  {
    key = "Tab",
    mods = "CTRL|SHIFT",

    action = wezterm.action_callback(
      function(window, pane)
        local vars =
          pane:get_user_vars()

        if vars.NVIM_ACTIVE == "1" then
          window:perform_action(
            act.SendKey({
              key = "F14",
              mods = "NONE",
            }),
            pane
          )
        else
          window:perform_action(
            act.ActivateTabRelative(-1),
            pane
          )
        end
      end
    ),
  },

  -- =======================================================
  -- Fullscreen
  -- =======================================================

  {
    key = "Enter",

    mods = "ALT",

    action =
      act.ToggleFullScreen,
  },

  -- =======================================================
  -- Debug overlay
  -- =======================================================

  {
    key = "l",

    mods = "CTRL|SHIFT",

    action =
      act.ShowDebugOverlay,
  },
}

return config
