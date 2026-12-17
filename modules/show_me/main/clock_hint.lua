local Text = require "widgets/text"

local TRANSITION_TIME = 0.25
local TRANSITION_OFFSET = 16

local function GetClockHint(clock)
    local phase = clock._showme_clock_phase
    local segments = clock._showme_clock_segments[phase]
    local remaining = math.ceil(segments * TUNING.SEG_TIME * (1 - clock._showme_clock_timeinphase))
    local minutes = math.floor(remaining / 60)
    local seconds = remaining % 60

    return string.format("%s\n%d:%02d", MY_STRINGS.clock_hint[phase], minutes, seconds)
end

local function UpdateClockHint(clock)
    clock._showme_clock_incoming:SetString(GetClockHint(clock))
end

local function CancelTask(clock, field)
    local task = clock[field]
    if task ~= nil then
        task:Cancel()
        clock[field] = nil
    end
end

local function FinishTransition(clock)
    CancelTask(clock, "_showme_clock_transition_task")
    clock._showme_clock_outgoing:Hide()
    clock._showme_clock_incoming:SetPosition(5, 0, 0)
    clock._showme_clock_incoming:SetColour(clock._showme_clock_text_colour)
    clock._showme_clock_incoming:Show()
    clock._text:Hide()
end

local function StartTransition(clock)
    clock._showme_clock_active = true
    UpdateClockHint(clock)

    local colour = clock._showme_clock_text_colour
    clock._showme_clock_outgoing:SetString(clock._text:GetString())
    clock._showme_clock_outgoing:SetPosition(5, 0, 0)
    clock._showme_clock_outgoing:SetColour(colour[1], colour[2], colour[3], colour[4])
    clock._showme_clock_outgoing:Show()

    clock._text:Hide()
    clock._showme_clock_incoming:SetPosition(5, -TRANSITION_OFFSET, 0)
    clock._showme_clock_incoming:SetColour(colour[1], colour[2], colour[3], 0)
    clock._showme_clock_incoming:Show()

    local elapsed = 0
    local task
    task = clock.inst:DoPeriodicTask(FRAMES, function()
        elapsed = math.min(elapsed + FRAMES, TRANSITION_TIME)
        local progress = elapsed / TRANSITION_TIME
        local alpha = colour[4] * progress
        local y_offset = TRANSITION_OFFSET * progress

        clock._showme_clock_outgoing:SetPosition(5, y_offset, 0)
        clock._showme_clock_outgoing:SetColour(colour[1], colour[2], colour[3], colour[4] * (1 - progress))
        clock._showme_clock_incoming:SetPosition(5, -TRANSITION_OFFSET + y_offset, 0)
        clock._showme_clock_incoming:SetColour(colour[1], colour[2], colour[3], alpha)

        if progress >= 1 then
            FinishTransition(clock)
        end
    end)
    clock._showme_clock_transition_task = task
end

AddClassPostConstruct("widgets/uiclock", function(clock)
    local original_on_gain_focus = clock.OnGainFocus
    local original_on_lose_focus = clock.OnLoseFocus
    local original_update_day_string = clock.UpdateDayString
    local original_update_world_string = clock.UpdateWorldString
    local original_on_clock_tick = clock.OnClockTick
    local original_on_clock_segs_changed = clock.OnClockSegsChanged

    clock._showme_clock_segments = { day = 0, dusk = 0, night = 0 }
    clock._showme_clock_text_colour = clock._text:GetColour()
    clock._showme_clock_outgoing = clock:AddChild(Text(clock._text.font, 33))
    clock._showme_clock_incoming = clock:AddChild(Text(clock._text.font, 33))
    clock._showme_clock_outgoing:SetPosition(5, 0, 0)
    clock._showme_clock_incoming:SetPosition(5, 0, 0)
    clock._showme_clock_outgoing:SetColour(clock._showme_clock_text_colour)
    clock._showme_clock_incoming:SetColour(clock._showme_clock_text_colour)
    clock._showme_clock_outgoing:SetClickable(false)
    clock._showme_clock_incoming:SetClickable(false)
    clock._showme_clock_outgoing:Hide()
    clock._showme_clock_incoming:Hide()

    clock.UpdateDayString = function(self, ...)
        if self._showme_clock_active then
            UpdateClockHint(self)
        else
            return original_update_day_string(self, ...)
        end
    end

    clock.UpdateWorldString = function(self, ...)
        if self._showme_clock_active then
            UpdateClockHint(self)
        else
            return original_update_world_string(self, ...)
        end
    end

    clock.OnClockSegsChanged = function(self, data, ...)
        self._showme_clock_segments.day = data.day or 0
        self._showme_clock_segments.dusk = data.dusk or 0
        self._showme_clock_segments.night = data.night or 0
        return original_on_clock_segs_changed(self, data, ...)
    end

    clock.OnClockTick = function(self, data, ...)
        self._showme_clock_phase = data.phase
        self._showme_clock_timeinphase = data.timeinphase
        return original_on_clock_tick(self, data, ...)
    end

    clock.OnGainFocus = function(self, ...)
        local result = original_on_gain_focus(self, ...)
        CancelTask(self, "_showme_clock_delay_task")
        self._showme_clock_delay_task = self.inst:DoTaskInTime(2, function()
            self._showme_clock_delay_task = nil
            StartTransition(self)
        end)
        return result
    end

    clock.OnLoseFocus = function(self, ...)
        CancelTask(self, "_showme_clock_delay_task")
        CancelTask(self, "_showme_clock_transition_task")
        self._showme_clock_active = false
        self._showme_clock_outgoing:Hide()
        self._showme_clock_incoming:Hide()
        self._text:Show()
        return original_on_lose_focus(self, ...)
    end
end)