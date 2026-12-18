import * as z from 'zod/v4';

const luaStr = value => JSON.stringify(String(value)).replace(/\\u([0-9a-f]{4})/gi, '\\u{$1}');

function luaLiteral(value, depth = 0) {
  if (value === null || value === undefined || depth > 5) return 'nil';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  if (typeof value === 'number') return Number.isFinite(value) ? String(value) : 'nil';
  if (typeof value === 'string') return luaStr(value);
  if (Array.isArray(value)) {
    return '{ ' + value.slice(0, 64).map(item => luaLiteral(item, depth + 1)).join(', ') + ' }';
  }
  if (typeof value === 'object') {
    const entries = Object.entries(value)
      .slice(0, 64)
      .map(([k, v]) => `[${luaStr(k)}] = ${luaLiteral(v, depth + 1)}`);
    return '{ ' + entries.join(', ') + ' }';
  }
  return 'nil';
}

const ActorStatePreamble = `
local function __evalActorExpression(expression)
  local chunk, compileError = loadstring("return " .. expression)
  if not chunk then return nil, "compile error in expression: " .. tostring(compileError) end
  local ok, value = pcall(chunk)
  if not ok then return nil, "error evaluating expression: " .. tostring(value) end
  return value, nil
end

local function __instanceInfo(instance)
  if typeof(instance) ~= "Instance" then return nil end
  local result = { name = instance.Name, class = instance.ClassName }
  local ok, fullName = pcall(function() return instance:GetFullName() end)
  if ok then result.fullName = fullName end
  return result
end

local function __stateRegistry()
  if type(getgenv) ~= "function" then return nil end
  local ok, genv = pcall(getgenv)
  if not ok or type(genv) ~= "table" then return nil end
  if type(genv.__mcp_lua_states) ~= "table" then genv.__mcp_lua_states = {} end
  return genv.__mcp_lua_states
end

local __getActorStates = (type(getactorstates) == "function" and getactorstates)
  or (type(get_actor_states) == "function" and get_actor_states)
local __getActorFromState = (type(getactorfromstate) == "function" and getactorfromstate)
  or (type(get_actor_from_state) == "function" and get_actor_from_state)
local __getActorThreads = (type(getactorthreads) == "function" and getactorthreads)
  or (type(get_actor_threads) == "function" and get_actor_threads)
local __getCurrentActor = (type(getcurrentactor) == "function" and getcurrentactor)
  or (type(get_current_actor) == "function" and get_current_actor)
local __getStateEnv = (type(getstateenv) == "function" and getstateenv)
  or (type(get_state_env) == "function" and get_state_env)
local __runOnActor = (type(run_on_actor) == "function" and run_on_actor)
  or (type(runonactor) == "function" and runonactor)
local __runOnThread = (type(run_on_thread) == "function" and run_on_thread)
  or (type(runonthread) == "function" and runonthread)
local __getScriptThread = (type(getscriptthread) == "function" and getscriptthread)
  or (type(get_script_thread) == "function" and get_script_thread)

local function __extractActorsForState(state)
  local okMethod, list = pcall(function() return state:GetActors() end)
  if okMethod and type(list) == "table" then
    return list
  end
  if type(state) == "table" and typeof(state.__actor) == "Instance" then
    return { state.__actor }
  end
  if type(__getActorFromState) == "function" then
    local raw = type(state) == "table" and state.__rawState or state
    local okActor, actor = pcall(__getActorFromState, raw)
    if okActor and typeof(actor) == "Instance" then
      return { actor }
    end
  end
  return nil
end

local function __stateInfo(state, includeActors)
  if state == nil then return nil, "Lua state is nil" end
  local raw = type(state) == "table" and state.__rawState or state
  local result = { proxyType = typeof(raw), actors = {} }
  local okId, id = pcall(function() return state.Id end)
  if not okId or id == nil then
    id = tostring(raw)
  end
  result.id = id
  local okActor, isActorState = pcall(function() return state.IsActorState end)
  if okActor and isActorState ~= nil then
    result.isActorState = isActorState == true
  elseif type(__getActorFromState) == "function" then
    local okA, a = pcall(__getActorFromState, raw)
    result.isActorState = okA and typeof(a) == "Instance"
  end
  local okEvent, event = pcall(function() return state.Event end)
  if okEvent and event ~= nil then result.eventType = typeof(event) end
  if type(__getStateEnv) == "function" then
    local okEnv, senv = pcall(__getStateEnv, raw)
    if okEnv and type(senv) == "table" then result.hasStateEnv = true end
  end
  if includeActors ~= false then
    local actors = __extractActorsForState(state)
    if type(actors) == "table" then
      result.actorCount = #actors
      for i = 1, math.min(#actors, 200) do
        result.actors[#result.actors + 1] = __instanceInfo(actors[i])
      end
      result.actorsTruncated = #actors > 200
    end
  end
  local registry = __stateRegistry()
  if registry then
    local key = tostring(id)
    registry[key] = state
    result.reference = "getgenv().__mcp_lua_states[" .. string.format("%q", key) .. "]"
  end
  return result, nil
end

local function __resolveState(mode, expression)
  if mode == "current" then
    if type(getluastate) == "function" then
      local ok, state = pcall(getluastate)
      if not ok then return nil, "getluastate failed: " .. tostring(state) end
      return state, nil
    end
    if type(__getCurrentActor) == "function" then
      local okCur, curActor = pcall(__getCurrentActor)
      if okCur and typeof(curActor) == "Instance" and type(__getActorStates) == "function" and type(__getActorFromState) == "function" then
        local okSt, states = pcall(__getActorStates)
        if okSt and type(states) == "table" then
          for _, st in ipairs(states) do
            local okMatch, owner = pcall(__getActorFromState, st)
            if okMatch and owner == curActor then
              return { Id = tostring(st), IsActorState = true, __rawState = st, __actor = curActor }, nil
            end
          end
        end
      end
    end
    local running = coroutine.running()
    local par = (type(isparallel) == "function" and isparallel()) or (type(is_parallel) == "function" and is_parallel()) or false
    return { Id = tostring(running), IsActorState = par == true, __thread = running, __rawState = running }, nil
  end
  if mode == "game" then
    if type(getgamestate) == "function" then
      local ok, state = pcall(getgamestate)
      if not ok then return nil, "getgamestate failed: " .. tostring(state) end
      return state, nil
    end
    local running = coroutine.running()
    return { Id = "game:" .. tostring(running), IsActorState = false, __thread = running, __rawState = running }, nil
  end
  if expression == "" then return nil, "stateExpression is required when state='expression'." end
  local value, evalError = __evalActorExpression(expression)
  if evalError then return nil, evalError end
  if value == nil then return nil, "expression resolved to nil." end
  local okId, existingId = pcall(function() return value.Id end)
  if okId and existingId ~= nil then return value, nil end
  if typeof(value) == "Instance" then
    if value:IsA("Actor") then
      if type(getluastate) == "function" then
        local ok, state = pcall(getluastate, value)
        if ok and state ~= nil then return state, nil end
      end
      if type(__getActorStates) == "function" and type(__getActorFromState) == "function" then
        local okSt, states = pcall(__getActorStates)
        if okSt and type(states) == "table" then
          for _, st in ipairs(states) do
            local okMatch, owner = pcall(__getActorFromState, st)
            if okMatch and owner == value then
              return { Id = tostring(st), IsActorState = true, __rawState = st, __actor = value }, nil
            end
          end
        end
      end
      return { Id = "actor:" .. value:GetFullName(), IsActorState = true, __actor = value, __rawState = value }, nil
    elseif value:IsA("BaseScript") then
      if type(getluastate) == "function" then
        local ok, state = pcall(getluastate, value)
        if ok and state ~= nil then return state, nil end
      end
      if type(__getScriptThread) == "function" then
        local okTh, th = pcall(__getScriptThread, value)
        if okTh and typeof(th) == "thread" then
          return { Id = tostring(th), IsActorState = false, __thread = th, __rawState = th }, nil
        end
      end
    end
  elseif typeof(value) == "thread" then
    return { Id = tostring(value), IsActorState = false, __thread = value, __rawState = value }, nil
  elseif typeof(value) == "userdata" then
    return { Id = tostring(value), IsActorState = true, __rawState = value }, nil
  end
  return nil, "expression could not be resolved to a Lua state, Actor, BaseScript, or thread."
end
`;

export function adaptImportedTool(tool) {
  if (tool.name === 'packet-spy') {
    const input = tool.input.safeExtend({
      direction: z
        .enum(['outgoing', 'incoming', 'both'])
        .optional()
        .default('outgoing')
        .describe(
          "Traffic direction to capture: 'outgoing' (add_send_hook, default), 'incoming' (add_receive_hook when supported, e.g. Real), or 'both'."
        ),
    });
    return {
      ...tool,
      description:
        "WRITES LIVE GAME STATE — installs RakNet packet hooks (`raknet` / `RakNet`). Captures outgoing (`add_send_hook`), incoming (`add_receive_hook` when supported by the executor, such as Real), or both directions. Records direction, Size, Priority, Reliability, OrderingChannel, timestamp, and a hex payload preview. action='start' installs hooks (idempotent), 'fetch' returns captured packets newest-first without stopping, 'stop' removes hooks and clears the buffer. WARNING: packet-level interception can disconnect or flag the client — stop when done.",
      input,
      async execute({ action, direction = 'outgoing', limit = 100, previewBytes = 64, threadContext }, ctx) {
        const capLimit = Math.min(Math.max(Math.floor(limit), 1), 500);
        const capPreview = Math.min(Math.max(Math.floor(previewBytes), 0), 256);
        const source = `
if type(getgenv) ~= "function" then return { error = "getgenv is not available; cannot maintain the packet spy." } end
local __g = getgenv()
local rnet = (type(raknet) == "table" and raknet) or (type(RakNet) == "table" and RakNet)
if type(rnet) ~= "table" then
  return { error = "raknet / RakNet library is not available in this executor." }
end
local addSend = rnet.add_send_hook or rnet.addsendhook
local removeSend = rnet.remove_send_hook or rnet.removesendhook
local addRecv = rnet.add_receive_hook or rnet.addreceivehook
local removeRecv = rnet.remove_receive_hook or rnet.removereceivehook

local ACTION = ${luaStr(action)}
local DIRECTION = ${luaStr(direction)}

if ACTION == "start" then
  if __g.__mcp_packetSpy and __g.__mcp_packetSpy.active then
    return {
      started = false,
      alreadyActive = true,
      direction = __g.__mcp_packetSpy.direction or "outgoing",
      captured = #(__g.__mcp_packetSpy.logs or {}),
    }
  end
  local wantSend = DIRECTION == "outgoing" or DIRECTION == "both"
  local wantRecv = DIRECTION == "incoming" or DIRECTION == "both"
  if wantSend and type(addSend) ~= "function" then
    return { error = "raknet.add_send_hook is not available in this executor." }
  end
  if wantRecv and type(addRecv) ~= "function" then
    return { error = "raknet.add_receive_hook is not available in this executor." }
  end
  local state = { active = true, direction = DIRECTION, logs = {}, max = 500, preview = ${capPreview} }
  local function makeHook(dir)
    return function(packet)
      pcall(function()
        local s = __g.__mcp_packetSpy
        if not (s and s.active) then return end
        local rec = {
          direction = dir,
          timestamp = os.clock(),
          size = packet.Size,
          priority = packet.Priority,
          reliability = packet.Reliability,
          orderingChannel = packet.OrderingChannel,
        }
        local okStr, str = pcall(function() return packet.AsString end)
        if okStr and type(str) == "string" then
          local n = math.min(#str, s.preview)
          local hex = {}
          for i = 1, n do hex[i] = string.format("%02x", string.byte(str, i)) end
          rec.preview = table.concat(hex)
        end
        local logs = s.logs
        logs[#logs + 1] = rec
        if #logs > s.max then table.remove(logs, 1) end
      end)
    end
  end
  __g.__mcp_packetSpy = state
  if wantSend then
    state.sendHook = makeHook("outgoing")
    local ok, err = pcall(addSend, state.sendHook)
    if not ok then
      __g.__mcp_packetSpy = nil
      return { error = "add_send_hook failed: " .. tostring(err) }
    end
  end
  if wantRecv then
    state.recvHook = makeHook("incoming")
    local ok, err = pcall(addRecv, state.recvHook)
    if not ok then
      if state.sendHook and type(removeSend) == "function" then pcall(removeSend, state.sendHook) end
      __g.__mcp_packetSpy = nil
      return { error = "add_receive_hook failed: " .. tostring(err) }
    end
  end
  return { started = true, direction = DIRECTION, incomingSupported = type(addRecv) == "function" }
elseif ACTION == "fetch" then
  local s = __g.__mcp_packetSpy
  if not (s and s.logs) then return { error = "Packet spy is not active. Start it first.", active = false } end
  local logs, out = s.logs, {}
  for i = #logs, math.max(1, #logs - ${capLimit} + 1), -1 do out[#out + 1] = logs[i] end
  return { active = s.active == true, direction = s.direction or "outgoing", captured = #logs, packets = out }
else
  local s = __g.__mcp_packetSpy
  if not s then return { stopped = true, wasActive = false } end
  local removedSend, removedRecv = false, false
  if s.sendHook and type(removeSend) == "function" then removedSend = pcall(removeSend, s.sendHook) end
  if s.recvHook and type(removeRecv) == "function" then removedRecv = pcall(removeRecv, s.recvHook) end
  s.active = false
  __g.__mcp_packetSpy = nil
  return { stopped = true, hookRemoved = removedSend or removedRecv, sendHookRemoved = removedSend, receiveHookRemoved = removedRecv }
end
`;
        return { data: await ctx.runLuau(source, { threadContext, timeoutMs: 20000 }) };
      },
    };
  }

  if (tool.name === 'block-packets') {
    const input = tool.input.safeExtend({
      direction: z
        .enum(['outgoing', 'incoming', 'both'])
        .optional()
        .default('outgoing')
        .describe(
          "Traffic direction to filter: 'outgoing' (add_send_hook, default), 'incoming' (add_receive_hook when supported), or 'both'."
        ),
    });
    return {
      ...tool,
      description:
        "WRITES LIVE GAME STATE — installs RakNet packet filter hooks (`raknet` / `RakNet`) that DROP matching outgoing, incoming, or bidirectional packets when Size >= minSize and/or payload contains containsHex. action='start' installs hooks, 'stop' removes them. WARNING: blocking traffic can freeze replication or disconnect the client — use narrow criteria and stop promptly.",
      input,
      async execute({ action, direction = 'outgoing', minSize, containsHex, threadContext }, ctx) {
        const minSizeCode = minSize === undefined ? 'nil' : String(Math.floor(minSize));
        const containsCode = containsHex === undefined ? 'nil' : luaStr(containsHex.replace(/\s+/g, '').toLowerCase());
        const source = `
if type(getgenv) ~= "function" then return { error = "getgenv is not available; cannot maintain the packet blocker." } end
local __g = getgenv()
local rnet = (type(raknet) == "table" and raknet) or (type(RakNet) == "table" and RakNet)
if type(rnet) ~= "table" then return { error = "raknet / RakNet library is not available in this executor." } end
local addSend = rnet.add_send_hook or rnet.addsendhook
local removeSend = rnet.remove_send_hook or rnet.removesendhook
local addRecv = rnet.add_receive_hook or rnet.addreceivehook
local removeRecv = rnet.remove_receive_hook or rnet.removereceivehook
local DIRECTION = ${luaStr(direction)}

if ${luaStr(action)} == "start" then
  if __g.__mcp_packetBlock and __g.__mcp_packetBlock.active then
    return { started = false, alreadyActive = true, direction = __g.__mcp_packetBlock.direction or "outgoing" }
  end
  local wantSend = DIRECTION == "outgoing" or DIRECTION == "both"
  local wantRecv = DIRECTION == "incoming" or DIRECTION == "both"
  if wantSend and type(addSend) ~= "function" then return { error = "raknet.add_send_hook is not available in this executor." } end
  if wantRecv and type(addRecv) ~= "function" then return { error = "raknet.add_receive_hook is not available in this executor." } end
  local state = { active = true, direction = DIRECTION, minSize = ${minSizeCode}, contains = ${containsCode}, blocked = 0 }
  local function toHex(s)
    local hex = {}
    for i = 1, #s do hex[i] = string.format("%02x", string.byte(s, i)) end
    return table.concat(hex)
  end
  local function hook(packet)
    pcall(function()
      local s = __g.__mcp_packetBlock
      if not (s and s.active) then return end
      local match = true
      if s.minSize ~= nil and not (packet.Size and packet.Size >= s.minSize) then match = false end
      if match and s.contains ~= nil then
        local okStr, str = pcall(function() return packet.AsString end)
        if not (okStr and type(str) == "string" and string.find(toHex(str), s.contains, 1, true)) then
          match = false
        end
      end
      if match then
        s.blocked = s.blocked + 1
        packet:Block()
      end
    end)
  end
  __g.__mcp_packetBlock = state
  if wantSend then
    state.sendHook = hook
    local ok, err = pcall(addSend, hook)
    if not ok then __g.__mcp_packetBlock = nil; return { error = "add_send_hook failed: " .. tostring(err) } end
  end
  if wantRecv then
    state.recvHook = hook
    local ok, err = pcall(addRecv, hook)
    if not ok then
      if state.sendHook and type(removeSend) == "function" then pcall(removeSend, state.sendHook) end
      __g.__mcp_packetBlock = nil
      return { error = "add_receive_hook failed: " .. tostring(err) }
    end
  end
  return { started = true, direction = DIRECTION, minSize = ${minSizeCode}, contains = ${containsCode} }
else
  local s = __g.__mcp_packetBlock
  if not s then return { stopped = true, wasActive = false } end
  local removedSend, removedRecv = false, false
  if s.sendHook and type(removeSend) == "function" then removedSend = pcall(removeSend, s.sendHook) end
  if s.recvHook and type(removeRecv) == "function" then removedRecv = pcall(removeRecv, s.recvHook) end
  s.active = false
  local blocked = s.blocked or 0
  __g.__mcp_packetBlock = nil
  return { stopped = true, hookRemoved = removedSend or removedRecv, totalBlocked = blocked }
end
`;
        return { data: await ctx.runLuau(source, { threadContext, timeoutMs: 20000 }) };
      },
    };
  }

  if (tool.name === 'actor-capabilities') {
    return {
      ...tool,
      description:
        'Read-only capability matrix for parallel Luau Actors, state/thread introspection, and cross-state communication channels across Volt and Real/Synapse-style executors.',
      async execute({ threadContext }, ctx) {
        const source = `
local functions = {
  getactors = type(getactors) == "function" or type(get_actors) == "function",
  run_on_actor = type(run_on_actor) == "function" or type(runonactor) == "function",
  run_on_thread = type(run_on_thread) == "function" or type(runonthread) == "function",
  getluastate = type(getluastate) == "function",
  getgamestate = type(getgamestate) == "function",
  getactorstates = type(getactorstates) == "function" or type(get_actor_states) == "function",
  getactorthreads = type(getactorthreads) == "function" or type(get_actor_threads) == "function",
  getactorfromstate = type(getactorfromstate) == "function" or type(get_actor_from_state) == "function",
  getactorfromthread = type(getactorfromthread) == "function" or type(get_actor_from_thread) == "function",
  getcurrentactor = type(getcurrentactor) == "function" or type(get_current_actor) == "function",
  getdeletedactors = type(getdeletedactors) == "function" or type(get_deleted_actors) == "function",
  getstateenv = type(getstateenv) == "function" or type(get_state_env) == "function",
  getallthreads = type(getallthreads) == "function" or type(get_all_threads) == "function",
  getscriptthread = type(getscriptthread) == "function" or type(get_script_thread) == "function",
  isparallel = type(isparallel) == "function" or type(is_parallel) == "function",
  create_comm_channel = type(create_comm_channel) == "function" or type(createcommchannel) == "function",
  get_comm_channel = type(get_comm_channel) == "function" or type(getcommchannel) == "function",
  LuaStateProxy_new = type(LuaStateProxy) == "table" and type(LuaStateProxy.new) == "function",
}
local function eventInfo(value)
  if value == nil then return { available = false } end
  local ok, event = pcall(function() return value.Event end)
  local signal = (ok and event ~= nil) and event or value
  local okConnect, connect = pcall(function() return signal.Connect end)
  return {
    available = okConnect and type(connect) == "function",
    objectType = typeof(value),
    signalType = typeof(signal),
    wrappedEvent = ok and event ~= nil,
  }
end
local total, available = 0, 0
for _, value in pairs(functions) do total = total + 1; if value then available = available + 1 end end
local events = {
  on_actor_added = eventInfo(on_actor_added),
  on_actor_state_created = eventInfo(on_actor_state_created),
}
return { ok = true, total = total, availableCount = available, missingCount = total - available, functions = functions, events = events }
`;
        return { data: await ctx.runLuau(source, { threadContext, timeoutMs: 15000 }) };
      },
    };
  }

  if (tool.name === 'list-lua-states') {
    return {
      ...tool,
      description:
        'List active Actor Lua states via getactorstates/get_actor_states (supporting both Volt LuaStateProxy objects and Real/Synapse raw state handles mapped via getactorfromstate), capped at 256 states.',
      async execute({ includeActors = true, threadContext }, ctx) {
        const source = `
${ActorStatePreamble}
if type(__getActorStates) ~= "function" then return { error = "getactorstates is not available in this executor." } end
local ok, states = pcall(__getActorStates)
if not ok or type(states) ~= "table" then return { error = "getactorstates failed or did not return a table." } end
local out = {}
for i = 1, math.min(#states, 256) do
  local info = __stateInfo(states[i], ${includeActors ? 'true' : 'false'})
  if info then out[#out + 1] = info end
end
return { ok = true, count = #states, returned = #out, truncated = #states > #out, states = out }
`;
        return { data: await ctx.runLuau(source, { threadContext, timeoutMs: 30000 }) };
      },
    };
  }

  if (tool.name === 'get-lua-state') {
    return {
      ...tool,
      description:
        'Resolve the current state or an Actor/BaseScript/thread target state (supporting getluastate as well as getactorstates/getactorfromstate/getscriptthread fallbacks) and return serializable metadata plus a registry Reference.',
      async execute({ targetExpression = '', threadContext }, ctx) {
        const source = `
${ActorStatePreamble}
local state, err
if ${luaStr(targetExpression)} == "" then
  state, err = __resolveState("current", "")
else
  state, err = __resolveState("expression", ${luaStr(targetExpression)})
end
if err then return { error = err } end
local info, infoError = __stateInfo(state, true)
if infoError then return { error = infoError } end
info.ok = true
info.targetExpression = ${luaStr(targetExpression)} ~= "" and ${luaStr(targetExpression)} or nil
return info
`;
        return { data: await ctx.runLuau(source, { threadContext, timeoutMs: 20000 }) };
      },
    };
  }

  if (tool.name === 'get-lua-state-actors') {
    return {
      ...tool,
      async execute({ state = 'current', stateExpression = '', threadContext }, ctx) {
        const source = `
${ActorStatePreamble}
local proxy, err = __resolveState(${luaStr(state)}, ${luaStr(stateExpression)})
if err then return { error = err } end
local actors = __extractActorsForState(proxy) or {}
local out = {}
for i = 1, math.min(#actors, 200) do out[#out + 1] = __instanceInfo(actors[i]) end
local info = __stateInfo(proxy, false)
return { ok = true, state = info, count = #actors, returned = #out, truncated = #actors > #out, actors = out }
`;
        return { data: await ctx.runLuau(source, { threadContext, timeoutMs: 20000 }) };
      },
    };
  }

  if (tool.name === 'execute-lua-state') {
    return {
      ...tool,
      description:
        'WRITES LIVE GAME STATE. Resolve current/game/expression state and schedule Luau execution via LuaStateProxy:Execute, run_on_actor, or run_on_thread. Requires confirm=true.',
      async execute({ state = 'current', stateExpression = '', source: code, arguments: args = [], confirm = false, threadContext }, ctx) {
        if (confirm !== true) {
          return { data: { error: 'Refusing to execute code on a Lua state (writes executor/game state); pass confirm=true.' }, isError: true };
        }
        const encodedArgs = args.map(item => luaLiteral(item)).join(', ');
        const source = `
${ActorStatePreamble}
local proxy, err = __resolveState(${luaStr(state)}, ${luaStr(stateExpression)})
if err then return { error = err } end
local args = { ${encodedArgs} }
local sourceText = ${luaStr(code)}
local scheduledBy = nil
local okExec, execErr = pcall(function()
  if type(proxy) == "table" or typeof(proxy) == "userdata" then
    local execMethod = nil
    pcall(function() execMethod = proxy.Execute end)
    if type(execMethod) == "function" then
      proxy:Execute(sourceText, table.unpack(args, 1, #args))
      scheduledBy = "LuaStateProxy:Execute"
      return
    end
  end
  local actors = __extractActorsForState(proxy)
  if actors and typeof(actors[1]) == "Instance" and type(__runOnActor) == "function" then
    __runOnActor(actors[1], sourceText, table.unpack(args, 1, #args))
    scheduledBy = "run_on_actor"
    return
  end
  local targetThread = (type(proxy) == "table" and proxy.__thread) or (typeof(proxy) == "thread" and proxy) or nil
  if typeof(targetThread) == "thread" and type(__runOnThread) == "function" then
    __runOnThread(targetThread, sourceText, table.unpack(args, 1, #args))
    scheduledBy = "run_on_thread"
    return
  end
  error("No supported execution method (LuaStateProxy:Execute, run_on_actor, or run_on_thread) available for this state.")
end)
if not okExec then return { error = "State execution failed: " .. tostring(execErr) } end
return { ok = true, scheduled = true, method = scheduledBy, state = __stateInfo(proxy, false), argumentCount = #args, sourceBytes = #sourceText }
`;
        return { data: await ctx.runLuau(source, { threadContext, timeoutMs: 30000 }) };
      },
    };
  }

  return tool;
}
