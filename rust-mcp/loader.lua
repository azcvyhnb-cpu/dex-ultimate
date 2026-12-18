--!strict
-- Dex Explorer Rust MCP Loader v2.3.0 (https://github.com/azcvyhnb-cpu/dex-explorer-rust-mcp)
-- Features:
--   1. Bulletproof Delta Android + Desktop WebSocket HTTP-Tunnel (/bridge/http-tunnel)
--   2. Explorer > Save / Export > "Save to File" RuStudio XML (.rbxmx) Upgrade:
--      - Defaults Save to File to clean RuStudio-Ready XML (.rbxmx) matching dummy.rbxmx
--      - Supports BOTH .rbxmx (XML, default) and .rbxm (Binary) with zero assertion errors!
--      - Strips README scripts and heavy PhysicsData/PhysicalConfigData binary blobs
--      - Preserves 100% of wooxps/dex-explorer SHA-256 module verification!

local HttpService = game:GetService("HttpService")

local function installRustTunnel()
	local genv = (type(getgenv) == "function" and getgenv()) or _G
	local fenv = (type(getfenv) == "function" and getfenv(0)) or genv

	local wsLib = genv.WebSocket or fenv.WebSocket or WebSocket or websocket or (syn and syn.websocket)
	local wsConnect = wsLib and (wsLib.connect or wsLib.new)

	local origReq = genv.__DEX_RUST_ORIG_REQ
		or genv.request
		or fenv.request
		or request
		or http_request
		or (syn and syn.request)
		or (http and http.request)
	genv.__DEX_RUST_ORIG_REQ = origReq

	local function tunneledRequest(opts)
		if type(opts) == "table" and type(opts.Url) == "string" then
			local port, path = opts.Url:match("^https?://127%.0%.0%.1:(374%d%d)(/.*)$")
			if not port then
				port, path = opts.Url:match("^https?://localhost:(374%d%d)(/.*)$")
			end
			if port and path and type(wsConnect) == "function" then
				local okW, sock = pcall(wsConnect, "ws://127.0.0.1:" .. port .. "/bridge/http-tunnel")
				if okW and sock then
					local done = false
					local gotResp = false
					local respStatus, respBody = 500, ""

					local onMsg = sock.OnMessage
					if onMsg and onMsg.Connect then
						onMsg:Connect(function(raw)
							if type(raw) == "string" then
								local okJ, dec = pcall(function()
									return HttpService:JSONDecode(raw)
								end)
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
						sock.OnClose:Connect(function()
							done = true
						end)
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
					local okS = pcall(function()
						sock:Send(payload)
					end)

					if okS then
						local t0 = os.clock()
						while not done and (os.clock() - t0) < 6 do
							task.wait(0.015)
						end
					end
					pcall(function()
						sock:Close()
					end)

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
	if type(syn) == "table" then
		pcall(function()
			syn.request = tunneledRequest
		end)
	end
	if type(http) == "table" then
		pcall(function()
			http.request = tunneledRequest
		end)
	end
	return tunneledRequest
end

local function patchExplorerFileActions(source)
	local oldSaveModel = [[function Actions.SaveModel(targets, path, cancelled)
	checkTargets(targets)
	local selected, roots = {}, {}
	for _, node in ipairs(targets) do selected[node.Obj] = true end
	for _, node in ipairs(targets) do
		local ancestor = node.Obj.Parent
		while ancestor and not selected[ancestor] do ancestor = ancestor.Parent end
		if not ancestor then table.insert(roots,node.Obj) end
	end
	local ok, result = pcall(function()
		return buffer.tostring(service.SerializationService:SerializeInstancesAsync(roots))
	end)
	local bytes = if ok then result else nil
	if cancelled and cancelled() then return end
	if not bytes or bytes:sub(1,8) ~= "<roblox!" then
		local backend = Main.LoadModule("SaveBackend")
		backend.Run("Universal",nil,path,{
			mode = "custom", IsModel = true, Binary = true, ExtraInstances = roots,
			Callback = function(data) bytes = data end,
		})
	end
	assert(type(bytes) == "string" and bytes:sub(1,8) == "<roblox!", "The save provider could not produce a binary RBXM")
	if not cancelled or not cancelled() then env.writefile(path,bytes) end
end]]

	local newSaveModel = [[function Actions.SaveModel(targets, path, cancelled)
	checkTargets(targets)
	local selected, roots = {}, {}
	for _, node in ipairs(targets) do selected[node.Obj] = true end
	for _, node in ipairs(targets) do
		local ancestor = node.Obj.Parent
		while ancestor and not selected[ancestor] do ancestor = ancestor.Parent end
		if not ancestor then table.insert(roots,node.Obj) end
	end
	local wantXml = path:lower():sub(-6) == ".rbxmx"
	local bytes
	if not wantXml then
		local ok, result = pcall(function()
			return buffer.tostring(service.SerializationService:SerializeInstancesAsync(roots))
		end)
		bytes = if ok then result else nil
	end
	if cancelled and cancelled() then return end
	if wantXml then
		local backend = Main.LoadModule("SaveBackend")
		backend.Run("Universal",nil,path,{
			mode = "custom", IsModel = true, Binary = false, ReadMe = false,
			IgnoreDefaultProperties = true, RemovePlayerCharacters = true, NilInstances = false,
			ExtraInstances = roots,
			Callback = function(data) bytes = data end,
		})
		assert(type(bytes) == "string" and bytes:sub(1,7) == "<roblox", "The save provider could not produce a RuStudio XML RBXMX")
		bytes = bytes:gsub('<Item class="Script"[^>]*>%s*<Properties>.-<string name="Name">README</string>.-</Item>', "")
		bytes = bytes:gsub('<BinaryString name="PhysicsData">.-</BinaryString>', '<BinaryString name="PhysicsData" />')
		bytes = bytes:gsub('<BinaryString name="PhysicalConfigData">.-</BinaryString>', "")
	else
		if not bytes or bytes:sub(1,8) ~= "<roblox!" then
			local backend = Main.LoadModule("SaveBackend")
			backend.Run("Universal",nil,path,{
				mode = "custom", IsModel = true, Binary = true, ReadMe = false, ExtraInstances = roots,
				Callback = function(data) bytes = data end,
			})
		end
		assert(type(bytes) == "string" and bytes:sub(1,8) == "<roblox!", "The save provider could not produce a binary RBXM")
	end
	if not cancelled or not cancelled() then env.writefile(path,bytes) end
end]]

	local oldPrompt = [[		filePrompt(if extension=="csv" then "Save as CSV" elseif extension=="rbxm" then "Save to File" else "Save glTF",
			"Save","File name",stem .. "." .. extension,false,function(input,_,cancelled)
				if extension == "rbxm" then
					input = input:match("^%s*(.-)%s*$"):gsub("%.[^./\\]+$", "")
					assert(input:match("[^/\\]+$"), "Enter a model file name")
					input ..= ".rbxm"
				end
				local path = pathFor(input,{extension},extension)]]

	local newPrompt = [[		filePrompt(if extension=="csv" then "Save as CSV" elseif extension=="rbxm" then "Save to File (RuStudio XML)" else "Save glTF",
			"Save","File name",stem .. "." .. (if extension=="rbxm" then "rbxmx" else extension),false,function(input,_,cancelled)
				local chosenExt = extension
				if extension == "rbxm" then
					local trimmed = input:match("^%s*(.-)%s*$") or ""
					local isBin = trimmed:lower():sub(-5) == ".rbxm"
					chosenExt = if isBin then "rbxm" else "rbxmx"
					local baseName = trimmed:gsub("%.[^./\\]+$", "")
					assert(baseName:match("[^/\\]+$"), "Enter a model file name")
					input = baseName .. "." .. chosenExt
				end
				local path = pathFor(input,if extension=="rbxm" then {"rbxmx","rbxm"} else {extension},chosenExt)]]

	local function replaceLiteral(haystack, needle, repl)
		local s, e = haystack:find(needle, 1, true)
		if not s then
			return haystack, false
		end
		return haystack:sub(1, s - 1) .. repl .. haystack:sub(e + 1), true
	end

	local patched, ok1 = replaceLiteral(source, oldSaveModel, newSaveModel)
	local patched2, ok2 = replaceLiteral(patched, oldPrompt, newPrompt)
	if ok1 and ok2 then
		print("[DexRustMCP v2.3] Explorer Save to File upgraded to RuStudio XML (.rbxmx)!")
		return patched2
	end
	return source
end

local function installRuStudioSaveOptimizer()
	local genv = (type(getgenv) == "function" and getgenv()) or _G
	local origLoadstring = genv.__DEX_RUST_ORIG_LOADSTRING or loadstring
	genv.__DEX_RUST_ORIG_LOADSTRING = origLoadstring

	local function wrappedLoadstring(source, chunkName)
		if type(source) == "string" and type(chunkName) == "string" and chunkName:find("ExplorerFileActions.lua", 1, true) then
			source = patchExplorerFileActions(source)
		end

		local fn, err = origLoadstring(source, chunkName)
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
				if opts.Binary == nil then
					opts.Binary = false
				end
				if opts.ReadMe == nil then
					opts.ReadMe = false
				end
				if opts.IgnoreDefaultProperties == nil then
					opts.IgnoreDefaultProperties = true
				end
				if opts.RemovePlayerCharacters == nil then
					opts.RemovePlayerCharacters = true
				end
				if opts.NilInstances == nil then
					opts.NilInstances = false
				end
				return ussi(opts)
			end
		end
	end

	genv.loadstring = wrappedLoadstring
	return wrappedLoadstring
end

local tunneledReq = installRustTunnel()
local wrappedLoad = installRuStudioSaveOptimizer()

local ref = "b5a1109605d5360dfb90ef397d11e954af95bf0a"
local base = "https://raw.githubusercontent.com/wooxps/dex-explorer/" .. ref .. "/"
local path = "dex-explorer-rust/runtime/" .. ref .. ".lua"
local chunk

if type(readfile) == "function" then
	local ok, data = pcall(readfile, path)
	if ok and type(data) == "string" and #data > 0 then
		local compiled, value = pcall(loadstring, data, "@DexExplorerRust/Bootstrap")
		if compiled and type(value) == "function" then
			chunk = value
		end
	end
end

if not chunk then
	local data = game:HttpGet(base .. "src/Runtime/Bootstrap.luau")
	assert(type(data) == "string" and #data > 0, "Dex Explorer Rust bootstrap download returned no source")
	local problem
	chunk, problem = loadstring(data, "@DexExplorerRust/Bootstrap")
	assert(chunk, "Dex Explorer Rust bootstrap failed: " .. tostring(problem))
	if type(makefolder) == "function" then
		pcall(makefolder, "dex-explorer-rust")
		pcall(makefolder, "dex-explorer-rust/runtime")
	end
	if type(writefile) == "function" then
		pcall(writefile, path, data)
	end
end

if type(setfenv) == "function" and type(getfenv) == "function" then
	pcall(function()
		local cenv = setmetatable({
			request = tunneledReq,
			http_request = tunneledReq,
			loadstring = wrappedLoad,
		}, { __index = getfenv(chunk) })
		setfenv(chunk, cenv)
	end)
end

return chunk()(base)
