--!strict

do
	local parent = Instance.new("Folder", game)
	parent.Name = "PathAudit"
	local keyword = Instance.new("Folder", parent)
	keyword.Name = "end"
	local collision = Instance.new("Folder", keyword)
	collision.Name = "Name"
	local method = Instance.new("Folder", keyword)
	method.Name = "GetChildren"
	local quoted = Instance.new("Folder", collision)
	quoted.Name = 'a"b\\c'
	local duplicate = Instance.new("Folder", keyword)
	duplicate.Name = method.Name
	local useGetChildren = Settings.Explorer.CopyPathUseGetChildren
	Settings.Explorer.CopyPathUseGetChildren = true
	for _, object in { keyword, collision, method, quoted, duplicate } do
		local path = Explorer.GetInstancePath(object)
		local lookup = assert(loadstring("return " .. path))
		assert(lookup() == object, "copied path resolves the exact selected object")
	end
	Settings.Explorer.CopyPathUseGetChildren = false
	assert(assert(loadstring("return " .. Explorer.GetInstancePath(duplicate)))() == method, "name-only paths keep first-match behavior")
	Settings.Explorer.CopyPathUseGetChildren = useGetChildren
	parent:Destroy()

	local players = Instance.new("Players", game)
	local similarName = Instance.new("Player", players)
	similarName.Name = "AuditUserTwo"
	local savedClass, savedName = API.Classes.Players, plr.Name
	local savedClipboard = deps.env.setclipboard
	API.Classes.Players = { Name = "Players", Tags = { Service = true } }
	plr.Name = "AuditUser"
	local copied
	deps.env.setclipboard = function(value: string): ()
		copied = value
	end
	local saved = table.clone(Explorer.Selection.List)
	Explorer.SyncHistoryObject(players)
	Explorer.Selection:Set(nodes[similarName])
	Explorer.RightClickContext.Registered.COPY_PATH.OnClick()
	assert(copied == 'game:GetService("Players").AuditUserTwo', "another player's name must not become a LocalPlayer shortcut")
	Explorer.Selection:SetTable(saved)
	deps.env.setclipboard = savedClipboard
	API.Classes.Players, plr.Name = savedClass, savedName
	players:Destroy()
	Explorer.SyncHistoryObject(players)
end
print("PASS: Copy Path resolves reserved words, member-name collisions, quoted names, and duplicates")

do
	local saved = table.clone(Explorer.Selection.List)
	local group = Instance.new("Folder", workspace)
	local child = Instance.new("Part", group)
	local independent = Instance.new("Folder", workspace)
	local keep = Instance.new("Part", workspace)
	local alternate = Instance.new("Folder", workspace)
	for _, object in { group, independent, keep, alternate } do
		Explorer.SyncHistoryObject(object)
	end
	local groupNode, childNode, independentNode, keepNode = nodes[group], nodes[child], nodes[independent], nodes[keep]
	Explorer.Selection:SetTable({ groupNode, childNode, independentNode, keepNode })
	Explorer.Selection.Piviot = childNode
	local updates = 0
	local changed = Explorer.Selection.Changed:Connect(function()
		updates += 1
	end)
	group:Destroy()
	independent:Destroy()
	for _, object in { child, group, independent } do
		game.DescendantRemoving:Fire(object)
	end
	flushTasks()
	assert(not nodes[group] and not nodes[child] and not nodes[independent], "removed objects leave the Explorer tree")
	assert(
		#Explorer.Selection.List == 1 and Explorer.Selection.List[1] == keepNode
			and not Explorer.Selection.Map[childNode] and Explorer.Selection.Piviot == keepNode and updates == 1,
		"one event batch clears removed objects and their descendants from the selection"
	)
	keep.Parent = alternate
	game.DescendantRemoving:Fire(keep)
	game.DescendantAdded:Fire(keep)
	flushTasks()
	assert(Explorer.Selection.List[1] == keepNode and updates == 1, "deferred events preserve the selection of a live instance")
	keep:Destroy()
	Explorer.SyncHistoryObject(keep)
	flushTasks()
	assert(#Explorer.Selection.List == 0 and updates == 2, "direct removal also clears the selection")
	changed:Disconnect()
	Explorer.Selection:SetTable(saved)
	alternate:Destroy()
	Explorer.SyncHistoryObject(alternate)
	Explorer.ForceUpdate()
end
print("PASS: externally deleted subtrees clear stale selections once and live reparenting retains selection")
