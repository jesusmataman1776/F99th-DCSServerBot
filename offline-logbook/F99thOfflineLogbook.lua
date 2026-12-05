-- F99th offline flight-event journal, candidate v0.1 (not activated)
-- Independent server hook; does not send commands or write to PostgreSQL.
local hook, players = {}, {}
local root = [[C:\F99th\OfflineLogbook\journal\]]
local session = tostring(os.time()) .. "-" .. tostring({}):gsub("[^%w]", "")
local seq, last_warn = 0, 0
local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return value end
end
local function player(id)
    if type(id) ~= "number" or id <= 1 then return nil end
    local ucid = safe(net.get_player_info, id, "ucid")
    if type(ucid) == "string" and ucid ~= "" then
        players[id] = {ucid=ucid, side=safe(net.get_player_info,id,"side"), slot=safe(net.get_player_info,id,"slot")}
    end
    return players[id]
end
local function roster()
    local result = {}
    for _, id in ipairs(safe(net.get_player_list) or {}) do
        local p = player(id)
        if p then result[tostring(id)] = p end
    end
    return result
end
local function record(kind, fields)
    if not DCS.isServer() then return end
    seq = seq + 1
    local data = {schema=1,node="PennsyServer",session=session,seq=seq,
        event_id="PennsyServer:"..session..":"..seq,utc_epoch=os.time(),
        mission=safe(DCS.getMissionName),model_time=safe(DCS.getModelTime),
        kind=kind,fields=fields}
    local ok, err = pcall(function()
        local line = net.lua2json(data)
        if type(line) ~= "string" then error("JSON encoding failed") end
        local f, why = io.open(root .. session .. ".jsonl", "ab")
        if not f then error(why) end
        local written, why2 = f:write(line, "\n")
        local flushed, why3 = f:flush()
        local closed, why4 = f:close()
        if not written or not flushed or not closed then error(why2 or why3 or why4 or "journal write failed") end
    end)
    if not ok and os.time()-last_warn >= 60 then
        last_warn=os.time()
        safe(net.log,"[F99th OfflineLogbook] "..tostring(err))
    end
end
function hook.onMissionLoadEnd() players={} record("mission_load",{players=roster()}) end
function hook.onSimulationStart() record("simulation_start",{players=roster()}) end
function hook.onSimulationStop() record("simulation_stop",{players=roster()}) end
function hook.onPlayerConnect(id) record("player_connect",{id=id,player=player(id)}) end
function hook.onPlayerStart(id) record("player_start",{id=id,player=player(id)}) end
function hook.onPlayerChangeSlot(id) record("slot_change",{id=id,player=player(id)}) end
function hook.onPlayerStop(id) record("player_stop",{id=id,player=player(id)}) end
function hook.onPlayerDisconnect(id, reason)
    record("player_disconnect",{id=id,reason=reason,player=player(id)})
    players[id]=nil
end
local event_types={takeoff=true,landing=true,eject=true,crash=true,pilot_death=true,kill=true,self_kill=true,disconnect=true}
function hook.onGameEvent(name,...)
    if not event_types[name] then return end
    local args={}
    for i=1,select("#",...) do
        local v=select(i,...)
        if type(v)=="string" or type(v)=="number" or type(v)=="boolean" then args[tostring(i)]=v end
    end
    record("game_event",{name=name,args=args,players=roster()})
end
DCS.setUserCallbacks(hook)
record("hook_loaded",{players=roster()})
