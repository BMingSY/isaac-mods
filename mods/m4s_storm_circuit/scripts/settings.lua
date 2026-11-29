-- The displayed language and the saved choice belong to this client.
return function(mod)
    local settings = { language = "zh" }
    if mod:HasData() and mod:LoadData() == "en" then
        settings.language = "en"
    end
    local handle, release
    local function selectLanguage(language)
        if (language == "en" or language == "zh") and language ~= settings.language then
            settings.language = language
            mod:SaveData(language)
            return true
        end
    end
    function settings.attach(lan)
        handle = lan
        if lan.RegisterMenuSetting then
            if release then
                release()
            end
            release = lan:RegisterMenuSetting({
                id = "hud-language",
                name = "M4S 语言 / Language",
                choices = { "简体中文 / Chinese", "English" },
                selected = settings.language == "zh" and 1 or 2,
                onChange = function(index)
                    selectLanguage(index == 2 and "en" or "zh")
                end,
            })
        end
    end
    mod:AddCallback(ModCallbacks.MC_EXECUTE_CMD, function(_, command, args)
        if command == "m4slang" then
            local changed = selectLanguage((args or ""):lower():match("^%s*(.-)%s*$"))
            if changed and handle then
                -- The lobby reads the initial selection on registration.
                settings.attach(handle)
            end
            Isaac.ConsoleOutput("M4S " .. settings.language .. "   |   m4slang zh / m4slang en\n")
        end
    end)
    return settings
end
