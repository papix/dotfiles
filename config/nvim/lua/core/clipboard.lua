-- tmux内のリモート/ヘッドレス環境ではOSC52を優先してコピー連携を安定化
local function env_present(name)
    local value = vim.env[name]
    return value ~= nil and value ~= ""
end

local function has_local_clipboard()
    if vim.fn.has("mac") == 1 or vim.fn.has("macunix") == 1 then
        return vim.fn.executable("pbcopy") == 1
    end

    if env_present("DISPLAY") and (vim.fn.executable("xclip") == 1 or vim.fn.executable("xsel") == 1) then
        return true
    end

    if env_present("WAYLAND_DISPLAY") and (vim.fn.executable("wl-copy") == 1 or vim.fn.executable("waycopy") == 1) then
        return true
    end

    return false
end

local function is_remote_session()
    return env_present("SSH_CONNECTION") or env_present("SSH_TTY")
end

if env_present("TMUX") and (is_remote_session() or not has_local_clipboard()) then
    vim.g.clipboard = "osc52"
end
