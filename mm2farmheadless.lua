--[[
  Requires a configuration! Example below (everything is optional, defaults shown):

  getgenv().Settings = {
    Enabled = true,
    AutoFarm = {
      Enabled = true,
      ResetOnBagFull = true,
      ReturnToSpawn = true,
      CoinRank = 1,
      AllowedCoinTypes = { "Coin", "Candy" },
      Method = {
        Type = "Tween",
        TweenSpeed = 25,
        Delay = 0,
        BodyPart = "HipHeight",
        Offset = 0,
        CoinTimeout = 2,
        SkipTime = 5,
        FreezeSettle = 0.1,
        Rotation = 0
      },
      Lobby = {
        Enabled = true,
        Depth = 25
      },
      PreRound = {
        Enabled = true,
        Depth = 25
      },
      Round = {
        Innocent = { Enabled = true },
        Murderer = { Enabled = true },
        Sheriff = { Enabled = true },
        Hero = { Enabled = true }
      }
    },
    AutoVote = {
      Enabled = false,
      Maps = { "Barn", "House 2", 3214477411 }
    },
    Miscellaneous = {
      AntiAFK = true,
      AutoRejoin = true,
      Rendering = true,
      MaxFPS = 60
    },
    SessionGoal = {
      Amount = 0,
      Metric = "Total"
    },
    Webhooks = {
      Enabled = false,
      Url = "",
      PingUserId = "",
      Cooldown = 5,
      Events = { "Loaded", "BagFull", "RoundSummary", "Died", "Rejoin", "Stuck", "LowEfficiency", "SessionSummary" }
    }
  }
]]

if not game:IsLoaded() then game.Loaded:Wait() end

if getgenv().Loaded then return end
if getgenv().Settings == nil then return end
if game.PlaceId ~= 142823291 then return end
getgenv().Loaded = true

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

local Player = game.Players.LocalPlayer
local CurrentJobId = game.JobId
local Gameplay = game:GetService("ReplicatedStorage").Remotes.Gameplay

local function Bool(Value, Default)
    if type(Value) == "boolean" then return Value end
    return Default
end

local function Num(Value, Default, Min)
    if type(Value) == "number" and Value >= Min then return Value end
    return Default
end

local function Pick(Value, Options, Default)
    if type(Value) == "string" then
        local Lower = string.lower(Value)
        for _, Option in ipairs(Options) do
            if string.lower(Option) == Lower then return Option end
        end
    end
    return Default
end

local function Table(Value)
    if type(Value) == "table" then return Value end
    return {}
end

local function ResetSetting(Value)
    if type(Value) == "boolean" or type(Value) == "table" then return Value end
    return true
end

local function ResolveRank(Value)
    if type(Value) == "function" then
        local Ok, Result = pcall(Value)
        Value = Ok and Result or 1
    elseif type(Value) == "table" then
        local Min, Max = tonumber(Value[1] or Value.Min), tonumber(Value[2] or Value.Max)
        if Min and Max then
            if Min > Max then Min, Max = Max, Min end
            Value = math.random(math.floor(Min), math.floor(Max))
        else
            Value = 1
        end
    end
    return math.max(1, math.floor(tonumber(Value) or 1))
end

local function ResolveRotation(Value)
    if type(Value) == "number" then
        return Vector3.new(Value, 0, 0)
    elseif type(Value) == "table" then
        return Vector3.new(
            tonumber(Value.X or Value.x or Value[1]) or 0,
            tonumber(Value.Y or Value.y or Value[2]) or 0,
            tonumber(Value.Z or Value.z or Value[3]) or 0
        )
    end
    return Vector3.zero
end

local ResolvedSettings
local ResolvedSource
local ResolveAgainAt = 0

local function Resolve()
    local Source = getgenv().Settings
    local Now = os.clock()
    if ResolvedSettings and rawequal(Source, ResolvedSource) and Now < ResolveAgainAt then
        return ResolvedSettings
    end
    local S = Table(Source)
    local Root = Bool(S.Enabled, true)
    local AF = Table(S.AutoFarm)
    local M = Table(AF.Method)
    local L = Table(AF.Lobby)
    local P = Table(AF.PreRound)
    local R = Table(AF.Round)
    local Misc = Table(S.Miscellaneous)

    local MethodType = Pick(M.Type, { "Tween", "Teleportation" }, "Tween")

    local Cfg = {
        Enabled = Root,
        AutoFarm = {
            Enabled = Root and Bool(AF.Enabled, true),
            ResetOnBagFull = ResetSetting(AF.ResetOnBagFull),
            ReturnToSpawn = Bool(AF.ReturnToSpawn, true),
            CoinRank = AF.CoinRank == nil and 1 or AF.CoinRank,
            AllowedCoinTypes = AF.AllowedCoinTypes,
            Method = {
                Type = MethodType,
                TweenSpeed = Num(M.TweenSpeed, 25, 0.01),
                Delay = Num(M.Delay, 0, 0),
                BodyPart = Pick(M.BodyPart, { "HipHeight", "Torso", "Head" }, "HipHeight"),
                Offset = type(M.Offset) == "number" and M.Offset or 0,
                CoinTimeout = Num(M.CoinTimeout, 2, 0.1),
                SkipTime = Num(M.SkipTime, 5, 0),
                FreezeSettle = Num(M.FreezeSettle, 0.1, 0),
                Rotation = ResolveRotation(M.Rotation)
            },
            Lobby = {
                Enabled = Bool(L.Enabled, true),
                Depth = Num(L.Depth, 25, 0)
            },
            PreRound = {
                Enabled = Bool(P.Enabled, true),
                Depth = Num(P.Depth, 25, 0)
            },
            Round = {
                Innocent = { Enabled = Bool(Table(R.Innocent).Enabled, true) },
                Murderer = { Enabled = Bool(Table(R.Murderer).Enabled, true) },
                Sheriff = { Enabled = Bool(Table(R.Sheriff).Enabled, true) },
                Hero = { Enabled = Bool(Table(R.Hero).Enabled, true) }
            }
        }
    }

    local V = Table(S.AutoVote)
    Cfg.AutoVote = {
        Enabled = Root and Bool(V.Enabled, false),
        Maps = Table(V.Maps)
    }

    local Goal = Table(S.SessionGoal)
    Cfg.SessionGoal = {
        Amount = math.floor(Num(Goal.Amount, 0, 0)),
        Metric = type(Goal.Metric) == "string" and Goal.Metric or "Total"
    }

    Cfg.Misc = {
        AntiAFK = Bool(Misc.AntiAFK, true),
        AutoRejoin = Bool(Misc.AutoRejoin, true),
        Rendering = Bool(Misc.Rendering, true),
        MaxFPS = Num(Misc.MaxFPS, 60, 1)
    }

    ResolvedSource = Source
    ResolvedSettings = Cfg
    ResolveAgainAt = Now + 0.1
    return Cfg
end

local WebhookState = {
    LastEvent = {},
    RecentSends = {},
    Queue = {},
    WorkerActive = false,
    PlayerAvatarBustUrl = nil,
    PlayerAvatarBustRetryAt = 0
}

local WebhookColors = {
    Loaded = 0x43B581,
    BagFull = 0xE5A447,
    RoundStarted = 0x5865F2,
    RoundSummary = 0x5865F2,
    Died = 0xE05252,
    Rejoin = 0x5865F2,
    Stuck = 0xE05252,
    LowEfficiency = 0xE5A447,
    SessionSummary = 0x43B581
}

local function GetWebhookConfig()
    local Settings = getgenv().Settings
    local Config = type(Settings) == "table" and Settings.Webhooks or nil
    if type(Config) ~= "table" or Config.Enabled ~= true then return nil end
    if type(Config.Url) ~= "string" or Config.Url == "" then return nil end
    if not string.match(Config.Url, "^https://discord%.com/api/webhooks/")
        and not string.match(Config.Url, "^https://discordapp%.com/api/webhooks/") then
        return nil
    end
    return Config
end

local function GetWebhookEventOptions(Config, EventName)
    local Events = Table(Config and Config.Events)
    local Value = Events[EventName]
    if type(Value) == "table" then return Value end
    return {}
end

local function IsWebhookEventEnabled(Config, EventName)
    if not Config then return false end
    local Events = Table(Config.Events)
    local Value = Events[EventName]
    if type(Value) == "boolean" then return Value end
    if type(Value) == "table" then return Value.Enabled == true end
    return table.find(Events, EventName) ~= nil
end

local function AddField(Fields, Name, Value, Inline)
    if #Fields >= 25 or Name == nil or Value == nil then return end
    local FieldName = tostring(Name)
    local FieldValue = tostring(Value)
    if FieldName == "" or FieldValue == "" then return end
    if #FieldName > 256 then FieldName = string.sub(FieldName, 1, 253) .. "..." end
    if #FieldValue > 1024 then FieldValue = string.sub(FieldValue, 1, 1021) .. "..." end
    table.insert(Fields, {
        name = FieldName,
        value = FieldValue,
        inline = Inline == true
    })
end

local function GetIsoTimestamp()
    local Ok, Value = pcall(function()
        return DateTime.now():ToIsoDate()
    end)
    if Ok and type(Value) == "string" then return Value end
    return os.date("!%Y-%m-%dT%H:%M:%SZ")
end

local function GetRequestStatus(Response)
    if type(Response) ~= "table" then return nil end
    return tonumber(Response.StatusCode or Response.Status or Response.status_code)
end

local function NormalizeEmbedText(Value)
    local Text = string.lower(tostring(Value or ""))
    Text = string.gsub(Text, "[%s%p]+", "")
    return Text
end

local function GetPlayerAvatarBustUrl(Config)
    local Appearance = Table(Config and Config.Appearance)
    local ConfiguredUrl = Appearance.AvatarBustUrl
    if type(ConfiguredUrl) == "string" and string.match(ConfiguredUrl, "^https://") then
        return ConfiguredUrl
    end

    if WebhookState.PlayerAvatarBustUrl then
        return WebhookState.PlayerAvatarBustUrl
    end
    if os.clock() < WebhookState.PlayerAvatarBustRetryAt then return nil end
    WebhookState.PlayerAvatarBustRetryAt = os.clock() + 60

    local ThumbnailUrl = "https://thumbnails.roblox.com/v1/users/avatar-bust?userIds="
        .. tostring(Player.UserId)
        .. "&size=150x150&format=Png&isCircular=false"
    local Ok, Response = pcall(function()
        return request({ Url = ThumbnailUrl, Method = "GET" })
    end)
    if not Ok or type(Response) ~= "table" or Response.Success == false then return nil end

    local Status = GetRequestStatus(Response)
    if Status and (Status < 200 or Status >= 300) then return nil end

    local DecodedOk, Body = pcall(function()
        return HttpService:JSONDecode(Response.Body)
    end)
    if not DecodedOk or type(Body) ~= "table" or type(Body.data) ~= "table" then return nil end

    local Entry = Body.data[1]
    local ImageUrl = type(Entry) == "table" and Entry.imageUrl or nil
    if type(ImageUrl) == "string" and string.match(ImageUrl, "^https://") then
        WebhookState.PlayerAvatarBustUrl = ImageUrl
    end
    return WebhookState.PlayerAvatarBustUrl
end

local function QueueWebhookRequest(RequestData)
    table.insert(WebhookState.Queue, RequestData)
    if WebhookState.WorkerActive then return end
    WebhookState.WorkerActive = true
    task.spawn(function()
        while true do
            if #WebhookState.Queue == 0 then
                WebhookState.WorkerActive = false
                if #WebhookState.Queue == 0 then break end
                WebhookState.WorkerActive = true
            end
            local Item = table.remove(WebhookState.Queue, 1)
            if not Item then continue end
            local MaxPerMinute = Item.MaxMessagesPerMinute
            if MaxPerMinute > 0 then
                while true do
                    local Now = os.clock()
                    local Kept = {}
                    for _, SentAt in ipairs(WebhookState.RecentSends) do
                        if Now - SentAt < 60 then table.insert(Kept, SentAt) end
                    end
                    WebhookState.RecentSends = Kept
                    if #WebhookState.RecentSends < MaxPerMinute then break end
                    local WaitFor = math.max(0.1, 60 - (Now - WebhookState.RecentSends[1]))
                    task.wait(WaitFor)
                end
            end

            local Attempts = 0
            local MaxRetries = Item.RetryCount
            local Delivered = false
            repeat
                Attempts += 1
                table.insert(WebhookState.RecentSends, os.clock())
                local Ok, Response = pcall(function()
                    return request({
                        Url = Item.Url,
                        Method = "POST",
                        Headers = { ["Content-Type"] = "application/json" },
                        Body = HttpService:JSONEncode(Item.Payload)
                    })
                end)
                local Status = Ok and GetRequestStatus(Response) or nil
                Delivered = Ok
                    and type(Response) == "table"
                    and Response.Success ~= false
                    and Status ~= nil
                    and Status >= 200
                    and Status < 300
                if not Delivered and Attempts <= MaxRetries then
                    task.wait(Item.RetryDelay)
                end
            until Delivered or Attempts > MaxRetries
        end
    end)
end

local function SendWebhook(EventName, Title, Description, Fields, OverrideColor, BypassCooldown)
    local Config = GetWebhookConfig()
    if not Config or not IsWebhookEventEnabled(Config, EventName) then return false end

    local Now = os.clock()
    local LastSent = WebhookState.LastEvent[EventName]
    if not BypassCooldown and LastSent and Now - LastSent < Num(Config.Cooldown, 5, 0) then return false end

    local EmbedFields = {}
    for _, Field in ipairs(Fields or {}) do
        AddField(EmbedFields, Field.name, Field.value, Field.inline)
    end
    AddField(EmbedFields, "Player", Player.Name, true)

    local EmbedTitle = tostring(Title or EventName)
    local EmbedDescription = tostring(Description or "")
    local Embed = {
        title = EmbedTitle,
        color = tonumber(OverrideColor) or WebhookColors[EventName] or 0x5865F2,
        fields = EmbedFields,
        timestamp = GetIsoTimestamp(),
        footer = { text = "MM2 AutoFarm" }
    }
    if EmbedDescription ~= "" and NormalizeEmbedText(EmbedDescription) ~= NormalizeEmbedText(EmbedTitle) then
        Embed.description = EmbedDescription
    end
    local AvatarUrl = GetPlayerAvatarBustUrl(Config)
    if AvatarUrl then Embed.thumbnail = { url = AvatarUrl } end

    local Payload = {
        username = "MM2 Farm",
        embeds = { Embed },
        allowed_mentions = { parse = {}, users = {}, roles = {} }
    }
    local UserId = tostring(Config.PingUserId or "")
    if (EventName == "Died" or EventName == "Stuck") and string.match(UserId, "^%d+$") then
        Payload.content = "<@" .. UserId .. ">"
        Payload.allowed_mentions.users = { UserId }
    end

    WebhookState.LastEvent[EventName] = Now
    QueueWebhookRequest({
        Url = Config.Url,
        Payload = Payload,
        MaxMessagesPerMinute = 8,
        RetryCount = 1,
        RetryDelay = 2
    })
    return true
end

local function NewStats()
    return { Total = 0, ByType = {} }
end

local function AddStat(Stats, CoinType)
    if type(Stats) ~= "table" then return end
    local TypeName = type(CoinType) == "string" and CoinType or "Unknown"
    Stats.Total = (Stats.Total or 0) + 1
    Stats.ByType = Table(Stats.ByType)
    Stats.ByType[TypeName] = (Stats.ByType[TypeName] or 0) + 1
end

local function GetMetricCount(Stats, Metric)
    if type(Stats) ~= "table" then return 0 end
    local Lower = string.lower(tostring(Metric or "Total"))
    if Lower == "total" or Lower == "items" or Lower == "all" then return Stats.Total or 0 end
    local Count = 0
    for Name, Amount in pairs(Table(Stats.ByType)) do
        local TypeName = string.lower(tostring(Name))
        if Lower == "candies" or Lower == "candy" then
            if string.find(TypeName, "cand") then Count += Amount end
        elseif Lower == "coins" or Lower == "coin" then
            if string.find(TypeName, "coin") then Count += Amount end
        else
            if TypeName == Lower then Count += Amount end
        end
    end
    return Count
end

local function FormatStatsBreakdown(Stats)
    local Entries = {}
    for Name, Amount in pairs(Table(Stats and Stats.ByType)) do
        table.insert(Entries, { Name = tostring(Name), Amount = tonumber(Amount) or 0 })
    end
    table.sort(Entries, function(A, B) return string.lower(A.Name) < string.lower(B.Name) end)
    local Lines = {}
    for _, Entry in ipairs(Entries) do
        table.insert(Lines, Entry.Name .. ": " .. tostring(Entry.Amount))
    end
    return #Lines > 0 and table.concat(Lines, "\n") or "None"
end

local function FormatDuration(Seconds)
    local Total = math.max(0, math.floor(tonumber(Seconds) or 0))
    local Hours = math.floor(Total / 3600)
    local Minutes = math.floor((Total % 3600) / 60)
    local Remainder = Total % 60
    if Hours > 0 then return string.format("%02d:%02d:%02d", Hours, Minutes, Remainder) end
    return string.format("%02d:%02d", Minutes, Remainder)
end

local function FormatCoinTypes(Value)
    if Value == nil then return "nil" end
    if type(Value) ~= "table" then return string.format("%q", tostring(Value)) end
    local Values = {}
    for Key, Entry in pairs(Value) do
        if type(Key) == "number" and type(Entry) == "string" then
            table.insert(Values, string.format("%q", Entry))
        elseif type(Key) == "string" and Entry == true then
            table.insert(Values, "[" .. string.format("%q", Key) .. "] = true")
        end
    end
    table.sort(Values)
    return "{ " .. table.concat(Values, ", ") .. " }"
end

local function FormatResetSetting(Value)
    if type(Value) ~= "table" then return tostring(Value) end
    local Values = {}
    for Key, Entry in pairs(Value) do
        if type(Key) == "number" and type(Entry) == "string" then
            table.insert(Values, string.format("%q", Entry))
        elseif type(Key) == "string" and type(Entry) == "boolean" then
            table.insert(Values, "[" .. string.format("%q", Key) .. "] = " .. tostring(Entry))
        end
    end
    table.sort(Values)
    return "{ " .. table.concat(Values, ", ") .. " }"
end

local function FormatCoinRank(Value)
    if type(Value) == "function" then return "custom" end
    if type(Value) == "table" then
        return tostring(Value[1] or Value.Min or 1) .. "-" .. tostring(Value[2] or Value.Max or 1)
    end
    return tostring(Value)
end

local function ResetAllowedForRole(Value, Role)
    if type(Value) == "boolean" then return Value end
    if type(Value) ~= "table" then return true end
    if type(Role) ~= "string" then return false end
    local Lower = string.lower(Role)
    for Key, Entry in pairs(Value) do
        if type(Key) == "number" then
            if type(Entry) == "string" and string.lower(Entry) == Lower then return true end
        elseif type(Key) == "string" and Entry == true and string.lower(Key) == Lower then
            return true
        end
    end
    return false
end

local function IsCoinTypeAllowed(Allowed, CoinType)
    if type(CoinType) ~= "string" then return false end
    if type(Allowed) ~= "table" or next(Allowed) == nil then return true end
    if Allowed[CoinType] == true then return true end
    for _, Value in ipairs(Allowed) do
        if Value == CoinType then return true end
    end
    return false
end

if Resolve().Misc.AntiAFK then
    if getconnections then
        for _, Connection in pairs(getconnections(Player.Idled)) do
            if Connection["Disable"] then Connection["Disable"](Connection)
            elseif Connection["Disconnect"] then Connection["Disconnect"](Connection) end
        end
    else
        Player.Idled:Connect(function()
            game:GetService("VirtualUser"):CaptureController()
            game:GetService("VirtualUser"):ClickButton2(Vector2.new())
        end)
    end
end

local SessionGoalReached = false

GuiService.ErrorMessageChanged:Connect(function(ErrorMessage)
    if SessionGoalReached then return end
    if Resolve().Misc.AutoRejoin and ErrorMessage and ErrorMessage ~= "" then
        local WebhookConfig = GetWebhookConfig()
        local RejoinOptions = GetWebhookEventOptions(WebhookConfig, "Rejoin")
        if WebhookConfig and IsWebhookEventEnabled(WebhookConfig, "Rejoin") then
            local ShouldNotify = RejoinOptions.NotifyOnError ~= false or RejoinOptions.NotifyOnAttempt ~= false
            if ShouldNotify then
                SendWebhook("Rejoin", "Rejoin Attempt", "Roblox error detected; rejoin requested.", {
                    { name = "Error", value = string.sub(tostring(ErrorMessage), 1, 900), inline = false },
                    { name = "Action", value = "Teleport requested", inline = true },
                    { name = "Place ID", value = tostring(game.PlaceId), inline = true }
                })
            end
            if RejoinOptions.NotifyOnNextLoad == true then
                getgenv().__AutoFarmPendingRejoin = true
            end
        end
        task.wait()
        if not SessionGoalReached then
            TeleportService:TeleportToPlaceInstance(game.PlaceId, CurrentJobId, Player)
        end
    end
end)

local AutoFarm = {}
AutoFarm.__index = AutoFarm

function AutoFarm.New(Player)
    local Self = setmetatable({}, AutoFarm)
    Self.Player = Player
    Self.BagFull = false
    Self.RoundActive = false
    Self.CurrentTween = nil
    Self.Respawning = false
    Self.Connections = {}
    Self.DiedThisRound = false
    Self.Anchored = false
    Self.Frozen = false
    Self.Parked = false
    Self.ParkedChar = nil
    Self.HoldCF = nil
    Self.Voting = false
    Self.Roles = {}
    Self.RoleListeners = {}
    Self.Elevated = false
    Self.GravForce = nil
    Self.CoinChange = 0
    Self.PreRound = false
    Self.PendingMapPark = false
    Self.ParkGeneration = 0
    Self.SpawnPos = nil
    Self.SessionStartedAt = os.clock()
    Self.RoundStartedAt = nil
    Self.RoundNumber = 0
    Self.CompletedRounds = 0
    Self.RoundReported = true
    Self.RoundStats = NewStats()
    Self.SessionStats = NewStats()
    Self.LastCollectionAt = os.clock()
    Self.StuckFailedChecks = 0
    Self.StuckAlerted = false
    Self.PendingDeathRespawn = false
    Self.LowEfficiencyStreak = 0
    Self.LowEfficiencyHistory = {}
    Self.LowEfficiencyAlerted = false
    Self.LowEfficiencyAlertCount = 0
    Self.Watched = setmetatable({}, { __mode = "k" })
    Self.Skip = setmetatable({}, { __mode = "k" })
    return Self
end

function AutoFarm:NotifyLoaded()
    local AF = Resolve().AutoFarm
    SendWebhook("Loaded", "Script Initialized", nil, {
        { name = "Method", value = AF.Method.Type .. " (" .. tostring(AF.Method.TweenSpeed) .. ")", inline = true },
        { name = "Coin Rank", value = FormatCoinRank(AF.CoinRank), inline = true },
        { name = "Reset On Full", value = FormatResetSetting(AF.ResetOnBagFull), inline = true }
    })
end

function AutoFarm:BeginRound(Notify)
    if self.RoundActive then
        local Config = GetWebhookConfig()
        if Config and (IsWebhookEventEnabled(Config, "RoundSummary")
            or IsWebhookEventEnabled(Config, "SessionSummary")
            or IsWebhookEventEnabled(Config, "LowEfficiency")) then
            self:FinishRound()
        end
    end
    self.RoundNumber += 1
    self.RoundStartedAt = os.clock()
    self.RoundStats = NewStats()
    self.RoundActive = true
    self.Voting = false
    self.RoundReported = false
    self.PreRound = false
    self.BagFull = false
    self.Respawning = false
    self.DiedThisRound = false
    self.LastCollectionAt = os.clock()
    self.StuckFailedChecks = 0
    self.StuckAlerted = false
    self.PendingDeathRespawn = false

    if Notify ~= false then
        SendWebhook("RoundStarted", "Round Started", "Round " .. tostring(self.RoundNumber) .. " started.", {
            { name = "Round", value = tostring(self.RoundNumber), inline = true },
            { name = "Farm Status", value = self:CanFarm(Resolve()) and "Ready" or "Waiting", inline = true }
        })
    end
end

function AutoFarm:EvaluateLowEfficiency(Stats)
    local Config = GetWebhookConfig()
    if not Config or not IsWebhookEventEnabled(Config, "LowEfficiency") then return end
    local Options = GetWebhookEventOptions(Config, "LowEfficiency")
    local Metric = tostring(Options.Metric or "Candies")
    local Threshold = Num(Options.ThresholdExclusive, 20, 0)
    local RequiredRounds = math.floor(Num(Options.ConsecutiveRounds, 3, 1))
    local Count = GetMetricCount(Stats, Metric)

    if Count < Threshold then
        self.LowEfficiencyStreak += 1
        table.insert(self.LowEfficiencyHistory, { Round = self.RoundNumber, Count = Count })
        while #self.LowEfficiencyHistory > RequiredRounds do table.remove(self.LowEfficiencyHistory, 1) end

        local NotifyOnce = Options.NotifyOncePerStreak ~= false
        if self.LowEfficiencyStreak >= RequiredRounds and (not self.LowEfficiencyAlerted or not NotifyOnce) then
            local Fields = {
                { name = "Metric", value = Metric, inline = true },
                { name = "Threshold", value = "< " .. tostring(Threshold), inline = true },
                { name = "Consecutive Rounds", value = tostring(self.LowEfficiencyStreak), inline = true },
                { name = "Average Per Round", value = string.format("%.2f", (function()
                    local Total = 0
                    for _, Entry in ipairs(self.LowEfficiencyHistory) do Total += Entry.Count end
                    return #self.LowEfficiencyHistory > 0 and Total / #self.LowEfficiencyHistory or 0
                end)()), inline = true }
            }
            if Options.IncludeRoundHistory ~= false then
                local History = {}
                for _, Entry in ipairs(self.LowEfficiencyHistory) do
                    table.insert(History, "Round " .. tostring(Entry.Round) .. ": " .. tostring(Entry.Count))
                end
                AddField(Fields, "Round History", table.concat(History, "\n"), false)
            end
            local Sent = SendWebhook("LowEfficiency", "Farm Efficiency Warning", "Farm is inefficient; reached low amount of " .. tostring(Count) .. " " .. string.lower(Metric) .. " collected in " .. tostring(self.LowEfficiencyStreak) .. " rounds straight.", Fields)
            if Sent then
                self.LowEfficiencyAlertCount += 1
                self.LowEfficiencyAlerted = true
            end
        end
    else
        if self.LowEfficiencyAlerted and Options.NotifyOnRecovery == true then
            SendWebhook("LowEfficiency", "Farm Efficiency Recovered", "Collection returned to the configured target.", {
                { name = "Metric", value = Metric, inline = true },
                { name = "Latest Round", value = tostring(Count), inline = true },
                { name = "Threshold", value = ">= " .. tostring(Threshold), inline = true },
                { name = "Previous Low Streak", value = tostring(self.LowEfficiencyStreak), inline = true }
            }, nil, true)
        end
        self.LowEfficiencyStreak = 0
        self.LowEfficiencyHistory = {}
        self.LowEfficiencyAlerted = false
    end
end

function AutoFarm:FinishRound()
    if not self.RoundActive or self.RoundReported then
        self.RoundActive = false
        self.PreRound = false
        self.BagFull = false
        self.StuckFailedChecks = 0
        self.StuckAlerted = false
        return
    end

    self.RoundReported = true
    local FinishedAt = os.clock()
    local Duration = self.RoundStartedAt and (FinishedAt - self.RoundStartedAt) or 0
    local Stats = self.RoundStats or NewStats()
    self.CompletedRounds += 1
    self:EvaluateLowEfficiency(Stats)

    local Config = GetWebhookConfig()
    local SummaryOptions = GetWebhookEventOptions(Config, "RoundSummary")
    local EveryRounds = math.floor(Num(SummaryOptions.EveryNRounds, 1, 1))
    local MinimumCollected = Num(SummaryOptions.OnlyIfCollectedAtLeast, 0, 0)
    if self.CompletedRounds % EveryRounds == 0 and (Stats.Total or 0) >= MinimumCollected then
        local Fields = {}
        if SummaryOptions.IncludeRoundNumber ~= false then
            AddField(Fields, "Round Number", self.RoundNumber, true)
        end
        AddField(Fields, "Items Collected", Stats.Total or 0, true)
        if SummaryOptions.IncludeDuration ~= false then
            AddField(Fields, "Round Duration", FormatDuration(Duration), true)
        end
        if SummaryOptions.IncludeCoinBreakdown ~= false then
            AddField(Fields, "Collection Breakdown", FormatStatsBreakdown(Stats), false)
            AddField(Fields, "Coins", GetMetricCount(Stats, "Coins"), true)
            AddField(Fields, "Candies", GetMetricCount(Stats, "Candies"), true)
        end
        if SummaryOptions.IncludeSessionTotals == true then
            AddField(Fields, "Session Items", self.SessionStats.Total or 0, true)
            if SummaryOptions.IncludeSessionBreakdown == true then
                AddField(Fields, "Session Breakdown", FormatStatsBreakdown(self.SessionStats), false)
            end
        end
        SendWebhook("RoundSummary", "Round Finished", nil, Fields)
    end

    local SessionOptions = GetWebhookEventOptions(Config, "SessionSummary")
    local SessionEvery = math.floor(Num(SessionOptions.EveryNRounds, 10, 1))
    if self.CompletedRounds > 0 and self.CompletedRounds % SessionEvery == 0 then
        local Fields = {}
        if SessionOptions.IncludeRoundsPlayed ~= false then
            AddField(Fields, "Rounds Played", self.CompletedRounds, true)
        end
        AddField(Fields, "Total Items", self.SessionStats.Total or 0, true)
        if SessionOptions.IncludeTotalCoins ~= false then
            AddField(Fields, "Total Coins", GetMetricCount(self.SessionStats, "Coins"), true)
        end
        if SessionOptions.IncludeTotalCandies ~= false then
            AddField(Fields, "Total Candies", GetMetricCount(self.SessionStats, "Candies"), true)
        end
        if SessionOptions.IncludeAveragePerRound ~= false then
            AddField(Fields, "Average Items / Round", string.format("%.2f", (self.SessionStats.Total or 0) / math.max(1, self.CompletedRounds)), true)
        end
        if SessionOptions.IncludeSessionDuration ~= false then
            AddField(Fields, "Session Duration", FormatDuration(os.clock() - self.SessionStartedAt), true)
        end
        if SessionOptions.IncludeLowEfficiencyWarnings ~= false then
            AddField(Fields, "Low-Efficiency Alerts", self.LowEfficiencyAlertCount or 0, true)
        end
        if SessionOptions.IncludeCollectionBreakdown ~= false then
            AddField(Fields, "Collection Breakdown", FormatStatsBreakdown(self.SessionStats), false)
        end
        SendWebhook("SessionSummary", "Session Summary", "Periodic session statistics.", Fields)
    end

    self:CancelTween()
    self.RoundActive = false
    self.PreRound = false
    self.BagFull = false
    self.StuckFailedChecks = 0
    self.StuckAlerted = false
end

function AutoFarm:NotifyBagFull(Current, Capacity, Action)
    local Config = GetWebhookConfig()
    if not Config or not IsWebhookEventEnabled(Config, "BagFull") then return end
    local Options = GetWebhookEventOptions(Config, "BagFull")
    if Action == "Character Reset" and Options.NotifyOnReset == false then return end
    if Action == "Return to Spawn" and Options.NotifyOnReturnToSpawn == false then return end

    local Fields = {
        { name = "Bag Status", value = "FULL", inline = true },
        { name = "Current / Capacity", value = tostring(Current) .. " / " .. tostring(Capacity), inline = true }
    }
    if Options.IncludeBagAction ~= false then AddField(Fields, "Action", Action, false) end
    if Options.IncludeRoundStats ~= false then
        AddField(Fields, "Round Items Collected", self.RoundStats.Total or 0, true)
        AddField(Fields, "Round Breakdown", FormatStatsBreakdown(self.RoundStats), false)
    end
    SendWebhook("BagFull", "Bag is Full", nil, Fields)
end

function AutoFarm:HandleDeath()
    if not self.RoundActive or self.DiedThisRound then return end
    self.DiedThisRound = true
    self.Respawning = true
    self.PendingDeathRespawn = true
    self:CancelTween()

    local Config = GetWebhookConfig()
    local Options = GetWebhookEventOptions(Config, "Died")
    if Options.NotifyOnDeath ~= false then
        local Fields = {
            { name = "Round Number", value = tostring(self.RoundNumber), inline = true },
            { name = "Round Items", value = tostring(self.RoundStats.Total or 0), inline = true },
            { name = "Respawn", value = "Pending", inline = true }
        }
        if Options.IncludeRoundStats ~= false then AddField(Fields, "Collection Breakdown", FormatStatsBreakdown(self.RoundStats), false) end
        SendWebhook("Died", "Player Died", "Player died during the round.", Fields)
    end
end

function AutoFarm:StartStuckMonitor()
    task.spawn(function()
        while self.Player and self.Player.Parent do
            local Config = GetWebhookConfig()
            local Options = GetWebhookEventOptions(Config, "Stuck")
            local Interval = Num(Options.CheckEverySeconds, 15, 1)
            task.wait(Interval)

            Config = GetWebhookConfig()
            if not Config or not IsWebhookEventEnabled(Config, "Stuck") then
                self.StuckFailedChecks = 0
                continue
            end
            Options = GetWebhookEventOptions(Config, "Stuck")
            local Cfg = Resolve()
            local HasActiveRound = self.RoundActive or Options.RequireActiveRound == false
            if not HasActiveRound or not Cfg.AutoFarm.Enabled or self.BagFull or self.Respawning or self.DiedThisRound then
                self.StuckFailedChecks = 0
                continue
            end

            local LastProgress = self.LastCollectionAt or self.RoundStartedAt or self.SessionStartedAt
            local NoCollectionSeconds = Num(Options.NoCollectionSeconds, 120, 1)
            if os.clock() - LastProgress >= NoCollectionSeconds then
                self.StuckFailedChecks += 1
                local RequiredChecks = math.floor(Num(Options.RequiredFailedChecks, 2, 1))
                if self.StuckFailedChecks >= RequiredChecks then
                    local NotifyOnce = Options.NotifyOnceUntilRecovery ~= false
                    if not self.StuckAlerted or not NotifyOnce then
                        local Sent = SendWebhook("Stuck", "Farm Stuck", "Farm is not collecting items.", {
                            { name = "Last Collection", value = FormatDuration(os.clock() - LastProgress) .. " ago", inline = true },
                            { name = "No-Collection Threshold", value = tostring(NoCollectionSeconds) .. "s", inline = true },
                            { name = "Failed Checks", value = tostring(self.StuckFailedChecks), inline = true },
                            { name = "Round Items", value = tostring(self.RoundStats.Total or 0), inline = true },
                            { name = "Farm Enabled", value = tostring(Cfg.AutoFarm.Enabled), inline = true },
                            { name = "Recovery", value = "Pending", inline = true }
                        })
                        if Sent then self.StuckAlerted = true end
                    end
                    if not NotifyOnce then self.StuckFailedChecks = 0 end
                end
            else
                self.StuckFailedChecks = 0
            end
        end
    end)
end


local function GetCharacter(Self) return Self.Player.Character end
local function GetHRP(Self)
    local Char = GetCharacter(Self)
    return Char and Char:FindFirstChild("HumanoidRootPart")
end
local function GetHumanoid(Self)
    local Char = GetCharacter(Self)
    return Char and Char:FindFirstChildWhichIsA("Humanoid")
end

function AutoFarm:AddConnection(Conn)
    for i = #self.Connections, 1, -1 do
        if not self.Connections[i].Connected then
            table.remove(self.Connections, i)
        end
    end

    table.insert(self.Connections, Conn)
    return Conn
end

function AutoFarm:CancelTween()
    if self.CurrentTween then
        self.CurrentTween:Cancel()
        self.CurrentTween = nil
    end
end

function AutoFarm:CanFarm(Cfg)
    return Cfg.AutoFarm.Enabled
        and self:IsRoleEnabled(Cfg)
        and self.RoundActive
        and not self.BagFull
        and not self.Respawning
        and not self.DiedThisRound
end

function AutoFarm:WaitingForRound(Cfg)
    return Cfg.AutoFarm.Enabled
        and not self.Respawning
        and (not self.RoundActive or self.DiedThisRound)
end

local function UprightRotation(HRP)
    local Look = HRP.CFrame.LookVector
    local Flat = Vector3.new(Look.X, 0, Look.Z)
    if Flat.Magnitude < 0.01 then Flat = Vector3.new(0, 0, -1) end
    return CFrame.lookAt(Vector3.zero, Flat.Unit)
end

local function FarmRotation(HRP, Angles)
    if Angles.X == 0 and Angles.Y == 0 and Angles.Z == 0 then
        return UprightRotation(HRP)
    end
    return CFrame.Angles(math.rad(Angles.X), math.rad(Angles.Y), math.rad(Angles.Z))
end

function AutoFarm:Anchor()
    local HRP = GetHRP(self)
    if HRP then
        HRP.AssemblyLinearVelocity = Vector3.zero
        HRP.AssemblyAngularVelocity = Vector3.zero
        HRP.Anchored = true
        self.Anchored = true
    end
end

function AutoFarm:Unanchor()
    local HRP = GetHRP(self)
    if HRP then HRP.Anchored = false end
    self.Anchored = false
end

function AutoFarm:Freeze(Hum)
    Hum.AutoRotate = false
    Hum.PlatformStand = true
    local Char = GetCharacter(self)
    local Animate = Char and Char:FindFirstChild("Animate")
    if Animate and Animate:IsA("LocalScript") then Animate.Disabled = true end
    local Animator = Hum:FindFirstChildOfClass("Animator")
    if Animator then
        for _, Track in ipairs(Animator:GetPlayingAnimationTracks()) do
            Track:Stop(0)
        end
    end
    self.Frozen = true
end

function AutoFarm:RemoveGravForce()
    if self.GravForce then
        local Att = self.GravForce.Attachment0
        self.GravForce:Destroy()
        if Att then Att:Destroy() end
        self.GravForce = nil
    end
end

function AutoFarm:Unfreeze()
    self.Frozen = false
    self:RemoveGravForce()
    local Hum = GetHumanoid(self)
    if Hum then
        Hum.PlatformStand = false
        Hum.AutoRotate = true
    end
    local Char = GetCharacter(self)
    local Animate = Char and Char:FindFirstChild("Animate")
    if Animate and Animate:IsA("LocalScript") then Animate.Disabled = false end
end

function AutoFarm:Release()
    self:CancelTween()
    self.Parked = false
    self.ParkedChar = nil
    self.HoldCF = nil
    if self.Anchored then self:Unanchor() end
    if self.Frozen then self:Unfreeze() end
end

function AutoFarm:HookPhysics()
    self:AddConnection(RunService.Stepped:Connect(function()
        if not self.Frozen then return end
        local Char = GetCharacter(self)
        if not Char then return end
        for _, Part in ipairs(Char:GetChildren()) do
            if Part:IsA("BasePart") then Part.CanCollide = false end
        end
    end))

    self:AddConnection(RunService.Heartbeat:Connect(function()
        local HRP = GetHRP(self)
        if not HRP then return end

        if self.Frozen then
            if not HRP.Anchored then
                HRP.AssemblyLinearVelocity = Vector3.zero
                HRP.AssemblyAngularVelocity = Vector3.zero
            end

            local Force = self.GravForce
            if not Force or Force.Parent ~= HRP then
                self:RemoveGravForce()
                local Att = Instance.new("Attachment")
                Att.Name = "FarmGravAtt"
                Att.Parent = HRP
                Force = Instance.new("VectorForce")
                Force.Name = "FarmGrav"
                Force.Attachment0 = Att
                Force.RelativeTo = Enum.ActuatorRelativeTo.World
                Force.ApplyAtCenterOfMass = true
                Force.Parent = HRP
                self.GravForce = Force
            end
            Force.Force = Vector3.new(0, workspace.Gravity * HRP.AssemblyMass, 0)
        elseif self.GravForce then
            self:RemoveGravForce()
        end

        if self.Parked and self.HoldCF and self.ParkedChar == GetCharacter(self) then
            if not HRP.Anchored then
                HRP.AssemblyLinearVelocity = Vector3.zero
                HRP.Anchored = true
                self.Anchored = true
            end
            if (HRP.Position - self.HoldCF.Position).Magnitude > 1 then
                HRP.CFrame = self.HoldCF
            end
        end
    end))
end

function AutoFarm:HookPreRound()
    self:AddConnection(Gameplay.TeleportToPart.OnClientEvent:Connect(function(Part)
        if typeof(Part) ~= "Instance" or not Part:IsA("BasePart") then
            return
        end

        self.ParkGeneration += 1
        self.Voting = false
        self:Release()

        self.SpawnPos = Part.Position
        self.PreRound = true
        self.PendingMapPark = true
    end))
end

function AutoFarm:Reset()
    if self.Respawning then return end
    self.Respawning = true
    self.BagFull = false
    self.DiedThisRound = true
    self:CancelTween()
    if self.Anchored then self:Unanchor() end
    local Hum = GetHumanoid(self)
    if Hum then
        Hum:ChangeState(Enum.HumanoidStateType.Dead)
    else
        local Char = GetCharacter(self)
        if Char then Char:BreakJoints() end
    end
    task.spawn(function()
        local NewChar = self.Player.CharacterAdded:Wait()
        if NewChar then self.Respawning = false end
    end)
end

function AutoFarm:ReturnToSpawn(Cfg)
    if not Cfg.AutoFarm.ReturnToSpawn or not self.SpawnPos then return end
    local HRP = GetHRP(self)
    local Hum = GetHumanoid(self)
    if not HRP or not Hum then return end
    self:CancelTween()
    HRP.AssemblyLinearVelocity = Vector3.zero
    HRP.AssemblyAngularVelocity = Vector3.zero
    HRP.CFrame = CFrame.new(self.SpawnPos + Vector3.new(0, Hum.HipHeight + 3, 0)) * UprightRotation(HRP)
    self.Elevated = false
end

function AutoFarm:HookDeath()
    local CRC = require(game:GetService("ReplicatedStorage").Modules.CurrentRoundClient)

    self:AddConnection(CRC.PlayerDataChanged.Event:Connect(function()
        local Data = CRC.GetLatestPlayerData()
        local MyData = Data and Data[self.Player.Name]
        if MyData and MyData.Dead == true and self.RoundActive and not self.DiedThisRound then
            self:HandleDeath()
        end
    end))

    local function Attach(Char)
        if self.DeathConnection then
            self.DeathConnection:Disconnect()
            self.DeathConnection = nil
        end
    
        local Hum = Char:FindFirstChildWhichIsA("Humanoid")
        if not Hum then return end
    
        self.DeathConnection = Hum.Died:Connect(function()
            if self.RoundActive and not self.DiedThisRound then
                self:HandleDeath()
            end
        end)
    end

    if self.Player.Character then Attach(self.Player.Character) end
    self:AddConnection(self.Player.CharacterAdded:Connect(function(Char)
        task.wait()
        local WasDeathRespawn = self.PendingDeathRespawn
        self.PendingDeathRespawn = false
        self.Respawning = false
        self.Elevated = false
        self.Parked = false
        self.ParkedChar = nil
        self.HoldCF = nil
        if WasDeathRespawn then
            local Config = GetWebhookConfig()
            local Options = GetWebhookEventOptions(Config, "Died")
            if Options.NotifyOnRespawn == true then
                SendWebhook("Died", "Player Respawned", "Player respawned.", {
                    { name = "Round Number", value = tostring(self.RoundNumber), inline = true },
                    { name = "Round Status", value = self.RoundActive and "Active" or "Ended", inline = true },
                    { name = "Farm Status", value = self:CanFarm(Resolve()) and "Ready" or "Waiting", inline = true }
                }, nil, true)
            end
        end
        Attach(Char)
    end))
end

local CRCModule

local function GetCRC()
    if CRCModule then return CRCModule end
    local Ok, Module = pcall(function()
        return require(game:GetService("ReplicatedStorage").Modules.CurrentRoundClient)
    end)
    if Ok then CRCModule = Module end
    return CRCModule
end

local function GetRoundData()
    local CRC = GetCRC()
    return CRC and CRC.PlayerData or nil
end

function AutoFarm:GetRole(Target)
    local Name = Target or self.Player.Name
    if typeof(Name) == "Instance" then Name = Name.Name end
    local Data = GetRoundData()
    local Info = Data and Data[Name]
    if type(Info) == "table" and type(Info.Role) == "string" then return Info.Role end
    return nil
end

function AutoFarm:GetRoles()
    local Roles = {}
    for Name, Info in pairs(GetRoundData() or {}) do
        if type(Info) == "table" and type(Info.Role) == "string" then
            Roles[Name] = Info.Role
        end
    end
    return Roles
end

function AutoFarm:GetPlayersWithRole(Role)
    local Names = {}
    for Name, PlayerRole in pairs(self:GetRoles()) do
        if PlayerRole == Role then table.insert(Names, Name) end
    end
    table.sort(Names)
    return Names
end

function AutoFarm:IsRole(Role, Target)
    return self:GetRole(Target) == Role
end

function AutoFarm:IsRoleEnabled(Cfg)
    local Role = self:GetRole()
    local Entry = Role and Cfg.AutoFarm.Round[Role]
    return Entry == nil or Entry.Enabled
end

function AutoFarm:OnRoleChanged(Callback)
    table.insert(self.RoleListeners, Callback)
    return function()
        local Index = table.find(self.RoleListeners, Callback)
        if Index then table.remove(self.RoleListeners, Index) end
    end
end

function AutoFarm:RefreshRoles()
    local Old = self.Roles
    local New = self:GetRoles()
    self.Roles = New
    local Changes = {}
    for Name, Role in pairs(New) do
        if Old[Name] ~= Role then table.insert(Changes, { Name, Role, Old[Name] }) end
    end
    for Name, Role in pairs(Old) do
        if New[Name] == nil then table.insert(Changes, { Name, nil, Role }) end
    end
    for _, Change in ipairs(Changes) do
        for _, Listener in ipairs(table.clone(self.RoleListeners)) do
            task.spawn(Listener, Change[1], Change[2], Change[3])
        end
    end
end

function AutoFarm:HookRoles()
    local CRC = GetCRC()
    if CRC then
        self:AddConnection(CRC.PlayerDataChanged.Event:Connect(function()
            self:RefreshRoles()
        end))
    end
    self:AddConnection(Gameplay.RoleSelect.OnClientEvent:Connect(function()
        task.defer(function() self:RefreshRoles() end)
    end))
    self:AddConnection(Gameplay.RoundStart.OnClientEvent:Connect(function()
        task.defer(function() self:RefreshRoles() end)
    end))
    self:RefreshRoles()
end

function AutoFarm:ShouldReset(Value)
    if type(Value) == "boolean" then return Value end
    return ResetAllowedForRole(Value, self:GetRole())
end

function AutoFarm:DetectCoins()
    self:AddConnection(Gameplay.CoinCollected.OnClientEvent:Connect(function(CoinType, Current, Capacity)
        if SessionGoalReached then return end
        if type(CoinType) ~= "string" or type(Current) ~= "number" or type(Capacity) ~= "number" then return end
        local Cfg = Resolve()
        if not IsCoinTypeAllowed(Cfg.AutoFarm.AllowedCoinTypes, CoinType) then return end
        if not self.RoundActive or self.BagFull or self.Respawning or self.DiedThisRound then return end

        AddStat(self.SessionStats, CoinType)
        if GetWebhookConfig() then
            AddStat(self.RoundStats, CoinType)
        end

        local Goal = Cfg.SessionGoal
        if Cfg.Enabled and Goal.Amount > 0 and GetMetricCount(self.SessionStats, Goal.Metric) >= Goal.Amount then
            SessionGoalReached = true
            self.Player:Kick(string.format("Session goal reached (%d %s).", Goal.Amount, Goal.Metric))
            return
        end

        self.LastCollectionAt = os.clock()
        self.StuckFailedChecks = 0
        if self.StuckAlerted then
            local WebhookConfig = GetWebhookConfig()
            local StuckOptions = GetWebhookEventOptions(WebhookConfig, "Stuck")
            if StuckOptions.NotifyOnRecovery == true then
                SendWebhook("Stuck", "Farm Recovered", "Farm resumed collecting items.", {
                    { name = "Last Collected Type", value = CoinType, inline = true },
                    { name = "Round Items", value = tostring(self.RoundStats.Total or 0), inline = true },
                    { name = "Recovery", value = "Collection detected", inline = true }
                }, nil, true)
            end
            self.StuckAlerted = false
        end

        if Current >= Capacity then
            self.BagFull = true
            local ShouldReset = self:ShouldReset(Cfg.AutoFarm.ResetOnBagFull)
            local Action = "No action"
            if Cfg.AutoFarm.Enabled then
                if ShouldReset then
                    Action = "Character Reset"
                elseif Cfg.AutoFarm.ReturnToSpawn and self.SpawnPos then
                    Action = "Return to Spawn"
                elseif Cfg.AutoFarm.ReturnToSpawn then
                    Action = "Return to Spawn unavailable"
                end
            end
            self:NotifyBagFull(Current, Capacity, Action)
            if Cfg.AutoFarm.Enabled then
                if ShouldReset then
                    self:Reset()
                else
                    self:ReturnToSpawn(Cfg)
                end
            end
        end
    end))
end

function AutoFarm:DetectRounds()
    local CRC = require(game:GetService("ReplicatedStorage").Modules.CurrentRoundClient)

    local MyData = CRC.PlayerData and CRC.PlayerData[self.Player.Name]
    if MyData then
        self:BeginRound(false)
        self.DiedThisRound = MyData.Dead == true
    end

    self:AddConnection(Gameplay.RoundStart.OnClientEvent:Connect(function()
        self:BeginRound(true)
    end))

    self:AddConnection(Gameplay.VictoryScreen.OnClientEvent:Connect(function()
        self:CancelTween()
        self:FinishRound()
    end))

    self:AddConnection(CRC.PlayerDataChanged.Event:Connect(function()
        local Data = CRC.GetLatestPlayerData()
        local IsEmpty = true
        for _ in pairs(Data) do IsEmpty = false break end
        if IsEmpty then
            self:CancelTween()
            self:FinishRound()
        end
    end))

    self:AddConnection(Gameplay.RoundEndFade.OnClientEvent:Connect(function()
        if self.RoundActive then
            self:CancelTween()
            self:FinishRound()
        end
    end))
end

function AutoFarm:GetNearestCoin(Cfg, ForceRank)
    local HRP = GetHRP(self)
    if not HRP then return nil end
    local Allowed = Cfg.AutoFarm.AllowedCoinTypes
    local Now = os.clock()
    local List = {}
    for _, Obj in pairs(workspace:GetChildren()) do
        local Container = Obj:FindFirstChild("CoinContainer")
        if Container then
            self:WatchContainer(Container)
            for _, Coin in pairs(Container:GetChildren()) do
                local SkipUntil = self.Skip[Coin]
                if (not SkipUntil or Now >= SkipUntil)
                    and IsCoinTypeAllowed(Allowed, Coin:GetAttribute("CoinID"))
                    and Coin:FindFirstChild("TouchInterest") then
                    table.insert(List, { Coin = Coin, Dist = (HRP.Position - Coin.Position).Magnitude })
                end
            end
        end
    end
    if #List == 0 then return nil end
    table.sort(List, function(A, B) return A.Dist < B.Dist end)
    local Rank = math.min(ForceRank or ResolveRank(Cfg.AutoFarm.CoinRank), #List)
    return List[Rank].Coin
end

function AutoFarm:GetBodyPart(Name)
    local Char = GetCharacter(self)
    if not Char then return nil end
    if Name == "Head" then
        return Char:FindFirstChild("Head")
    elseif Name == "Torso" then
        return Char:FindFirstChild("UpperTorso") or Char:FindFirstChild("Torso")
    end
    return nil
end

function AutoFarm:GetGoal(Coin, HRP, Hum, BodyPart, Offset, Angles)
    local Target = Coin.Position + Vector3.new(0, Offset, 0)
    local Rot = FarmRotation(HRP, Angles)
    local Part = self:GetBodyPart(BodyPart)
    if not Part then
        return CFrame.new(Target.X, Target.Y + Hum.HipHeight, Target.Z) * Rot
    end

    local PartOffset = HRP.CFrame:ToObjectSpace(Part.CFrame).Position
    return CFrame.new(Target - Rot:VectorToWorldSpace(PartOffset)) * Rot
end

function AutoFarm:TweenTo(Goal, Distance, Speed)
    local HRP = GetHRP(self)
    if not HRP then return end
    self:CancelTween()
    local Tween = TweenService:Create(
        HRP,
        TweenInfo.new(Distance / Speed, Enum.EasingStyle.Linear),
        { CFrame = Goal }
    )
    self.CurrentTween = Tween
    Tween:Play()
    return Tween
end

function AutoFarm:TouchCoin(Coin)
    local HRP = GetHRP(self)
    if typeof(firetouchinterest) ~= "function" then return false end
    if not HRP or not Coin or not Coin.Parent or not Coin:FindFirstChild("TouchInterest") then return false end
    if (HRP.Position - Coin.Position).Magnitude > 12 then return false end
    local Ok = pcall(function()
        firetouchinterest(HRP, Coin, 0)
        firetouchinterest(HRP, Coin, 1)
    end)
    return Ok
end

function AutoFarm:WatchContainer(Container)
    if self.Watched[Container] then return end

    local Connections = {}
    self.Watched[Container] = Connections

    local function Cleanup()
        for _, Conn in ipairs(Connections) do
            Conn:Disconnect()
        end

        table.clear(Connections)
        self.Watched[Container] = nil
    end

    Connections[1] = Container.DescendantAdded:Connect(function()
        self.CoinChange += 1
    end)

    Connections[2] = Container.DescendantRemoving:Connect(function()
        self.CoinChange += 1
    end)

    Connections[3] = Container.AncestryChanged:Connect(function()
        if not Container:IsDescendantOf(workspace) then
            Cleanup()
        end
    end)
end

function AutoFarm:WaitForCoinChange(Seconds)
    local Seen = self.CoinChange
    local End = os.clock() + Seconds
    repeat task.wait() until self.CoinChange ~= Seen or os.clock() >= End
end

function AutoFarm:WaitForCoin(Coin, Timeout, SkipTime, Retarget)
    local End = os.clock() + Timeout
    local Seen = self.CoinChange
    local Fired = false
    repeat
        task.wait()
        if not Coin.Parent or not Coin:FindFirstChild("TouchInterest") then return true end
        local Cfg = Resolve()
        if not self:CanFarm(Cfg) then return false end
        if not Fired and (not self.CurrentTween or self.CurrentTween.PlaybackState == Enum.PlaybackState.Completed) then
            Fired = true
            self:TouchCoin(Coin)
        end
        if Retarget and Cfg.AutoFarm.CoinRank == 1 and self.CoinChange ~= Seen then
            Seen = self.CoinChange
            local HRP = GetHRP(self)
            local Best = HRP and self:GetNearestCoin(Cfg, 1)
            if Best and Best ~= Coin
                and (HRP.Position - Best.Position).Magnitude + 1 < (HRP.Position - Coin.Position).Magnitude then
                return "retarget"
            end
        end
    until os.clock() >= End
    self.Skip[Coin] = os.clock() + SkipTime
    return false
end

function AutoFarm:Pause(Seconds, Settle)
    task.wait(Settle)
    if not self:CanFarm(Resolve()) then return end
    self:Anchor()
    local End = os.clock() + Seconds
    while os.clock() < End do
        task.wait()
        if not self:CanFarm(Resolve()) then return end
    end
end

function AutoFarm:GetTopY(Map)
    if not Map then return nil end
    local Cached = self.TopCache[Map]
    if Cached then return Cached end
    local Ok, CF, Size = pcall(function() return Map:GetBoundingBox() end)
    if Ok then
        local Y = CF.Position.Y + Size.Y / 2
        self.TopCache[Map] = Y
        return Y
    end
    return nil
end

function AutoFarm:Hide(Map, Height)
    local HRP = GetHRP(self)
    if not HRP then return end
    local Y = (self:GetTopY(Map) or (HRP.Position.Y + 50)) + Height
    HRP.CFrame = CFrame.new(HRP.Position.X, Y, HRP.Position.Z) * HRP.CFrame.Rotation
    self.Elevated = true
end

function AutoFarm:GetLobbySpot(Depth)
    local Lobby = workspace:FindFirstChild("Lobby")
    if not Lobby then return nil end
    local Ok, CF, Size = pcall(function() return Lobby:GetBoundingBox() end)
    if not Ok then return nil end
    local Y = math.max(CF.Position.Y - Size.Y / 2 - Depth, workspace.FallenPartsDestroyHeight + 20)
    return Vector3.new(CF.Position.X, Y, CF.Position.Z)
end

function AutoFarm:GetSpawnSpot(Depth)
    if not self.SpawnPos then return nil end
    local Y = math.max(self.SpawnPos.Y - Depth, workspace.FallenPartsDestroyHeight + 20)
    return Vector3.new(self.SpawnPos.X, Y, self.SpawnPos.Z)
end

function AutoFarm:ParkAt(Spot, Cfg)
    local Char = GetCharacter(self)
    local HRP = GetHRP(self)
    local Hum = GetHumanoid(self)

    if not Char or not HRP or not Hum then return end

    local Generation = self.ParkGeneration

    self:CancelTween()

    if self.Anchored then
        self:Unanchor()
    end

    self:Freeze(Hum)
    HRP.CFrame = CFrame.new(Spot) * UprightRotation(HRP)
    self.Elevated = true

    task.wait(Cfg.AutoFarm.Method.FreezeSettle)

    if Generation ~= self.ParkGeneration then return end

    if self:WaitingForRound(Resolve()) and GetHRP(self) == HRP then
        self:Anchor()
        self.HoldCF = HRP.CFrame
        self.Parked = true
        self.ParkedChar = Char
    end
end

function AutoFarm:ParkUnderLobby(Cfg)
    local Char = GetCharacter(self)
    local HRP = GetHRP(self)
    if not Char or not HRP then return end
    if self.Parked and self.ParkedChar == Char and HRP.Anchored then return end
    local Spot = self:GetLobbySpot(Cfg.AutoFarm.Lobby.Depth)
    if Spot then self:ParkAt(Spot, Cfg) end
end

function AutoFarm:ParkUnderSpawn(Cfg)
    local Char = GetCharacter(self)
    local HRP = GetHRP(self)
    if not Char or not HRP then return end
    if self.Parked and self.ParkedChar == Char and HRP.Anchored then return end
    local Spot = self:GetSpawnSpot(Cfg.AutoFarm.PreRound.Depth)
    if Spot then self:ParkAt(Spot, Cfg) end
end

function AutoFarm:StartFarmingLoop()
    task.spawn(function()
        local AppliedRendering
        local AppliedFPS
        while true do
            task.wait()

            local Cfg = Resolve()
            if Cfg.Misc.Rendering ~= AppliedRendering then
                RunService:Set3dRenderingEnabled(Cfg.Misc.Rendering)
                AppliedRendering = Cfg.Misc.Rendering
            end
            if setfpscap and Cfg.Misc.MaxFPS ~= AppliedFPS then
                setfpscap(Cfg.Misc.MaxFPS)
                AppliedFPS = Cfg.Misc.MaxFPS
            end

            if self.PendingMapPark then
                if Cfg.AutoFarm.Enabled
                    and Cfg.AutoFarm.PreRound.Enabled
                    and self.SpawnPos
                    and not self.DiedThisRound then
            
                    if not GetHRP(self) or not GetHumanoid(self) then
                        continue
                    end
            
                    self.PendingMapPark = false
                    self:ParkUnderSpawn(Cfg)
            
                    task.wait(0.2)
                    continue
                else
                    self.PendingMapPark = false
                end
            end

            if not self:CanFarm(Cfg) then
                if self.Voting then
                    self:Release()
                elseif self:WaitingForRound(Cfg) then
                    if self.PreRound and self.SpawnPos and Cfg.AutoFarm.PreRound.Enabled then
                        self:ParkUnderSpawn(Cfg)
                    elseif Cfg.AutoFarm.Lobby.Enabled then
                        self:ParkUnderLobby(Cfg)
                    else
                        self:Release()
                    end
                else
                    self:Release()
                end
                continue
            end

            local HRP = GetHRP(self)
            local Hum = GetHumanoid(self)
            if not HRP or not Hum then continue end

            local Method = Cfg.AutoFarm.Method
            self:Freeze(Hum)

            local Coin = self:GetNearestCoin(Cfg)
            if not Coin then
                self:WaitForCoinChange(0.3)
                continue
            end

            if self.Parked then
                self.Parked = false
                self.ParkedChar = nil
                self.HoldCF = nil
            end

            local Goal = self:GetGoal(Coin, HRP, Hum, Method.BodyPart, Method.Offset, Method.Rotation)
            local Result = false
            local Teleport = Method.Type ~= "Tween" or self.Elevated

            if self.Anchored then
                self:Unanchor()
                task.wait(0.1)
                HRP = GetHRP(self)
                Hum = GetHumanoid(self)
                if not HRP or not Hum then continue end
                Goal = self:GetGoal(Coin, HRP, Hum, Method.BodyPart, Method.Offset, Method.Rotation)
            end

            if not Teleport then
                HRP.CFrame = CFrame.new(HRP.Position) * Goal.Rotation
                local Distance = (Goal.Position - HRP.Position).Magnitude
                local Tween = self:TweenTo(Goal, Distance, Method.TweenSpeed)
                if Tween then
                    Result = self:WaitForCoin(Coin, Distance / Method.TweenSpeed + Method.CoinTimeout, Method.SkipTime, true)
                    self:CancelTween()
                end
            else
                HRP.CFrame = Goal
                if Method.Type == "Tween" then self.Elevated = false end
                Result = self:WaitForCoin(Coin, Method.CoinTimeout, Method.SkipTime, false)
            end

            if Result == true and Method.Delay > 0 then
                self:Pause(Method.Delay, Method.FreezeSettle)
            end
        end
    end)
end

local function ParseMapId(Value)
    if type(Value) == "number" then return Value end
    if type(Value) ~= "string" then return nil end
    local Text = tostring(Value)
    return tonumber(string.match(Text, "^%s*rbxassetid://(%d+)%s*$") or string.match(Text, "^%s*(%d+)%s*$"))
end

function AutoFarm:GetVotePads()
    local Lobby = workspace:FindFirstChild("Lobby")
    local Pads = Lobby and Lobby:FindFirstChild("VotePads")
    local List = {}
    if not Pads then return List end
    for _, Model in ipairs(Pads:GetChildren()) do
        local Pad = Model:FindFirstChild("Pad")
        local Info = Model:FindFirstChild("VoteInfoGui")
        local Container = Info and Info:FindFirstChild("Container")
        local MapInfo = Model:FindFirstChild("MapInfoGui")
        local Name = Container and Container:FindFirstChild("MapName")
        local Votes = Container and Container:FindFirstChild("Votes")
        local Icon = MapInfo and MapInfo:FindFirstChild("MapIcon")
        if Pad and Name and Votes and Icon then
            table.insert(List, { Pad = Pad, Name = Name, Votes = Votes, Icon = Icon })
        end
    end
    return List
end

function AutoFarm:IsVoteOpen()
    for _, Entry in ipairs(self:GetVotePads()) do
        if Entry.Icon.Image ~= "" then return true end
    end
    return false
end

function AutoFarm:CanVote(Generation)
    return (Generation == nil or self.ParkGeneration == Generation)
        and not self.PreRound
        and not self.PendingMapPark
        and not self.RoundActive
        and Resolve().AutoVote.Enabled
        and self:IsVoteOpen()
end

function AutoFarm:FindVoteTarget(Wanted)
    local Pads = self:GetVotePads()
    for _, Want in ipairs(Wanted) do
        local WantName = type(Want) == "string" and string.lower(string.match(Want, "^%s*(.-)%s*$")) or nil
        local WantId = ParseMapId(Want)
        for _, Entry in ipairs(Pads) do
            if Entry.Icon.Image ~= "" then
                local PadName = string.lower(string.match(Entry.Name.Text, "^%s*(.-)%s*$"))
                local PadId = tonumber(string.match(Entry.Icon.Image, "%d+"))
                if (WantName and PadName == WantName) or (WantId and PadId == WantId) then
                    return Entry
                end
            end
        end
    end
    return nil
end

local function VoteCount(Entry)
    return tonumber(string.match(Entry.Votes.Text, "%d+")) or 0
end

function AutoFarm:CastVote(Entry, Generation)
    if not self:CanVote(Generation) then return end
    local HRP = GetHRP(self)
    if not HRP then return end
    local Before = VoteCount(Entry)
    HRP.AssemblyLinearVelocity = Vector3.zero
    HRP.CFrame = Entry.Pad.CFrame + Vector3.new(0, 3, 0)
    local End = os.clock() + 1
    repeat
        task.wait()
    until not self:CanVote(Generation) or VoteCount(Entry) > Before or os.clock() >= End
end

function AutoFarm:ResetForVote(Generation)
    if not self:CanVote(Generation) then return end
    local Old = GetCharacter(self)
    local Hum = GetHumanoid(self)
    if Hum then
        Hum:ChangeState(Enum.HumanoidStateType.Dead)
    elseif Old then
        Old:BreakJoints()
    end
    local End = os.clock() + 10
    repeat
        task.wait()
    until not self:CanVote(Generation) or (GetCharacter(self) ~= Old and GetHRP(self) and GetHumanoid(self)) or os.clock() >= End
end

function AutoFarm:StartVoteLoop()
    task.spawn(function()
        while true do
            task.wait(0.2)
            local Generation = self.ParkGeneration
            if self:CanVote(Generation) then
                self.Voting = true
                self:Release()
                while self:CanVote(Generation) do
                    local Vote = Resolve().AutoVote
                    local Entry = self:FindVoteTarget(Vote.Maps)
                    if not Entry then break end
                    self:CastVote(Entry, Generation)
                    if not self:CanVote(Generation) then break end
                    self:ResetForVote(Generation)
                end
                self.Voting = false
                repeat task.wait(0.2) until not self:CanVote(Generation)
            end
        end
    end)
end

function AutoFarm:Load()
    local Farm = AutoFarm.New(Player)
    getgenv()._Farm = Farm
    Farm:HookPhysics()
    Farm:HookPreRound()
    Farm:HookDeath()
    Farm:HookRoles()
    Farm:DetectCoins()
    Farm:DetectRounds()
    Farm:StartFarmingLoop()
    Farm:StartVoteLoop()
    local WebhookConfig = GetWebhookConfig()
    if WebhookConfig and IsWebhookEventEnabled(WebhookConfig, "Stuck") then
        Farm:StartStuckMonitor()
    end
    Farm:NotifyLoaded()

    local RejoinOptions = GetWebhookEventOptions(WebhookConfig, "Rejoin")
    if getgenv().__AutoFarmPendingRejoin and WebhookConfig and IsWebhookEventEnabled(WebhookConfig, "Rejoin") and RejoinOptions.NotifyOnNextLoad == true then
        getgenv().__AutoFarmPendingRejoin = nil
        SendWebhook("Rejoin", "Script Loaded After Rejoin", "Script initialized after the rejoin attempt.", {
            { name = "Status", value = "Initialized", inline = true },
            { name = "Place ID", value = tostring(game.PlaceId), inline = true }
        }, nil, true)
    end
end

AutoFarm:Load()
