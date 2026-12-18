--!strict
-- Dex Ultimate v1.1.0 Loader (https://github.com/azcvyhnb-cpu/dex-ultimate)
-- Fixes & Upgrades in v1.1.0:
--   • FIXED loading-screen hang (BridgeUAIHarness module contract `{ Main = Main }`)
--   • Deferred plugin staging after Dex initializes (zero HTTP contention with FetchAPI/FetchRMD)
--   • Explicit error reporting if compile/init fails (no silent splash freeze)
--   • Native RuStudio XML (.rbxmx) Save-to-File + @UniversalSynSaveInstance XML defaults
--   • Delta Android WebSocket HTTP-Tunnel compatibility for dex-explorer-rust-mcp v2.4.0 (ports 37400-37499)

local HttpService = game:GetService("HttpService")
local REPO = "azcvyhnb-cpu/dex-ultimate"
local TAG = "v1.1.0"
local RELEASE_BASE = "https://github.com/" .. REPO .. "/releases/download/" .. TAG .. "/"
local BUNDLE_URL = RELEASE_BASE .. "DexUltimate.lua"

local PLUGINS = {
	"ultimate.command-palette.dexplugin",
	"ultimate.script-analysis.dexplugin",
	"ultimate.luau-formatter.dexplugin",
	"ultimate.color-tools.dexplugin",
	"ultimate.plugin-store.dexplugin",
	"ultimate.gotopartnext.dexplugin",
	"ultimate.uai-inspector.dexplugin",
}

local function installLocalTunnel()
	local genv = (type(getgenv) == "function" and getgenv()) or _G
	local fenv = (type(getfenv) == "function" and getfenv(0)) or genv
	local wsLib = genv.WebSocket or fenv.WebSocket or WebSocket or websocket or (syn and syn.websocket)
	local wsConnect = wsLib and (wsLib.connect or wsLib.new)
	local origReq = genv.__DEX_ULT_ORIG_REQ
		or genv.request
		or fenv.request
		or request
		or http_request
		or (syn and syn.request)
		or (http and http.request)
	genv.__DEX_ULT_ORIG_REQ = origReq

	if type(wsConnect) ~= "function" then
		return
	end

	local function tunneledRequest(opts)
		if type(opts) == "table" and type(opts.Url) == "string" then
			local port, path = opts.Url:match("^https?://127%.0%.0%.1:(374%d%d)(/.*)$")
			if not port then
				port, path = opts.Url:match("^https?://localhost:(374%d%d)(/.*)$")
			end
			if port and path then
				local okW, sock = pcall(wsConnect, "ws://127.0.0.1:" .. port .. "/bridge/http-tunnel")
				if okW and sock then
					local done, gotResp, respStatus, respBody = false, false, 500, ""
					if sock.OnMessage and sock.OnMessage.Connect then
						sock.OnMessage:Connect(function(raw)
							if type(raw) == "string" then
								local okJ, dec = pcall(function() return HttpService:JSONDecode(raw) end)
								if okJ and type(dec) == "table" then
									respStatus = tonumber(dec.status) or 200
									respBody = tostring(dec.body or "")
									gotResp = true
								end
							end
							done = true
						end)
					end
					if sock.OnClose and sock.OnClose.Connect then
						sock.OnClose:Connect(function() done = true end)
					end
					local auth = ""
					if type(opts.Headers) == "table" then
						auth = opts.Headers.Authorization or opts.Headers.authorization or ""
					end
					local payload = HttpService:JSONEncode({
						method = opts.Method or "GET",
						path = path,
						authorization = auth,
						body = type(opts.Body) == "string" and opts.Body or "",
					})
					local okS = pcall(function() sock:Send(payload) end)
					if okS then
						local t0 = os.clock()
						while not done and (os.clock() - t0) < 6 do
							task.wait(0.015)
						end
					end
					pcall(function() sock:Close() end)
					if gotResp then
						return {
							Success = (respStatus >= 200 and respStatus < 300),
							StatusCode = respStatus,
							Status = respStatus,
							Body = respBody,
							Headers = { ["content-type"] = "application/json" },
						}
					end
				end
			end
		end
		if type(origReq) == "function" then
			return origReq(opts)
		end
		return nil
	end

	genv.request = tunneledRequest
	genv.http_request = tunneledRequest
	pcall(function()
		fenv.request = tunneledRequest
		fenv.http_request = tunneledRequest
	end)
	if type(syn) == "table" then pcall(function() syn.request = tunneledRequest end) end
	if type(http) == "table" then pcall(function() http.request = tunneledRequest end) end
end

local function installRuStudioSaveDefaults()
	local genv = (type(getgenv) == "function" and getgenv()) or _G
	local origLoad = genv.__DEX_ULT_ORIG_LOADSTRING or loadstring
	genv.__DEX_ULT_ORIG_LOADSTRING = origLoad
	genv.loadstring = function(source, chunkName)
		local fn, err = origLoad(source, chunkName)
		if not fn or chunkName ~= "@UniversalSynSaveInstance" then
			return fn, err
		end
		return function(...)
			local ussi = fn(...)
			if type(ussi) ~= "function" then
				return ussi
			end
			return function(args)
				local opts = type(args) == "table" and table.clone(args) or {}
				if opts.Binary == nil then opts.Binary = false end
				if opts.ReadMe == nil then opts.ReadMe = false end
				if opts.IgnoreDefaultProperties == nil then opts.IgnoreDefaultProperties = true end
				if opts.RemovePlayerCharacters == nil then opts.RemovePlayerCharacters = true end
				if opts.NilInstances == nil then opts.NilInstances = false end
				return ussi(opts)
			end
		end
	end
end

local function stageBuiltinPluginsDeferred()
	if type(writefile) ~= "function" then
		return
	end
	task.delay(3, function()
		if type(makefolder) == "function" then
			pcall(makefolder, "dex-explorer")
			pcall(makefolder, "dex-explorer/plugins")
		end
		local added = 0
		for _, fname in ipairs(PLUGINS) do
			local dst = "dex-explorer/plugins/" .. fname
			local exists = false
			if type(isfile) == "function" then
				local okE, val = pcall(isfile, dst)
				exists = okE and val == true
			end
			if not exists then
				local okD, body = pcall(function() return game:HttpGet(RELEASE_BASE .. fname) end)
				if okD and type(body) == "string" and #body > 100 then
					local okW = pcall(writefile, dst, body)
					if okW then added += 1 end
				end
			end
		end
		if added > 0 then
			print(string.format("[DexUltimate %s] Staged %d plugin(s) into dex-explorer/plugins (open Menu > Plugins > +)", TAG, added))
		end
	end)
end

installLocalTunnel()
installRuStudioSaveDefaults()

local cacheDir = "dex-ultimate"
local cacheFile = cacheDir .. "/" .. TAG .. ".lua"
local source: string? = nil

if type(readfile) == "function" then
	local okR, data = pcall(readfile, cacheFile)
	if okR and type(data) == "string" and #data > 100000 then
		source = data
	end
end

if not source then
	local downloaded = game:HttpGet(BUNDLE_URL)
	assert(type(downloaded) == "string" and #downloaded > 100000, "DexUltimate download failed or returned empty source")
	source = downloaded
	if type(makefolder) == "function" then
		pcall(makefolder, cacheDir)
	end
	if type(writefile) == "function" then
		pcall(writefile, cacheFile, downloaded)
	end
end

local chunk, compileErr = loadstring(source :: string, "@DexUltimate/" .. TAG)
assert(chunk, "DexUltimate compile error: " .. tostring(compileErr))

stageBuiltinPluginsDeferred()

local okRun, ret = xpcall(chunk, function(e)
	return debug.traceback(tostring(e), 2)
end)
if not okRun then
	warn("[DexUltimate " .. TAG .. "] Runtime error during init:\n" .. tostring(ret))
	error("[DexUltimate] Init failed: " .. tostring(ret), 0)
end
print("[DexUltimate " .. TAG .. "] Ready! (183 modules + RuStudio XML + UAI Harness + 7 plugins staged)")
return ret
LUA