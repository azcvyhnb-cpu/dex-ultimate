from pathlib import Path
import subprocess,tempfile
ROOT=Path(__file__).resolve().parents[1]
lib=(ROOT/'src/Shared/Lib.lua').read_text()
loader=(ROOT/'main.lua').read_text(encoding='utf-8')
visibility=(ROOT/'src/Apps/Properties/Util/PropertyVisibility.lua').read_text(encoding='utf-8')
schema=(ROOT/'src/Apps/Properties/Util/PropertySchema.lua').read_text(encoding='utf-8')
props=(ROOT/'src/Apps/Properties/Properties.lua').read_text()
view=(ROOT/'src/Apps/Properties/Components/StudioPropertiesView.lua').read_text()
preview=(ROOT/'src/Apps/Properties/Components/PropertySoundPreview.lua').read_text()
program=(ROOT/'tests/roblox_mock.luau').read_text()+lib[lib.index('\tLib.StudioFont ='):lib.index('\n\tlocal renderStepped')]+'\nlocal View=(function()\n'+view+'\nend)().Main()\n'+r'''
local rows={}
for i=1,10000 do rows[i]=i%11==1 and {CategoryName="Data"} or {Name="Value"..i,Class="Instance",Tags={},ValueType={Name=i%7==0 and "bool" or "string",Category="Other"}} end
local layout=View.Layout(rows)
for _,height in ipairs({0,1,21,80,480}) do
 for _,offset in ipairs({0,1,25,26,47,100,10000,layout.Total,layout.Total+1000}) do
  local first,last,y=layout:Visible(offset,height)
  if height>0 then
   assert(layout.Offsets[first]<=y and layout.Offsets[first+1]>y,"first row contains scroll position")
   assert(layout.Offsets[last]<y+height and layout.Offsets[last+1]>=math.min(y+height,layout.Total),"last row covers viewport bottom")
   assert(last-first+1<=math.ceil(height/21)+1,"virtual row count stays bounded")
  else assert(last<first) end
 end
end
local viewList={rows[1],rows[2],rows[7],rows[3],rows[4],rows[5],rows[6]}
local Colors={Surface=Color3.fromRGB(25,26,31),Category=Color3.fromRGB(32,34,39),ReadOnly=Color3.fromRGB(73,77,90),Text=Color3.fromRGB(188,190,200)}
Settings.Properties={ScaleType=1}
local propsFrame=Instance.new("Frame") propsFrame.Size=UDim2.fromOffset(340,80)
local propEntries,autoUpdateObjs,expanded,checkboxes={},{},{},{}
local viewportWidth,viewportHeight,viewWindowWidth,viewWindowHeight
local main=Instance.new("Frame")
local content=Instance.new("Frame",main)
local corner=Instance.new("Frame",content) corner.Name="ScrollCorner"
local window={Gui=Instance.new('ScreenGui'),GuiElems={Main=main,Content=content}}
local function rail()
 local bar={Index=100000, Gui=Instance.new("Frame",content)}
 function bar:Update() self.Index=math.min(self.Index,math.max(0,self.TotalSpace-self.VisibleSpace)) end
 return bar
end
local scrollH, scrollV=rail(), rail()
local inputProp,inputTextBox
local inputBox=Instance.new("TextBox")
local Properties={Index=0,ScrollOffset=0,ColumnRatio=.5,ViewWidth=150,MinInputWidth=100,EntryIndent=20,EntryOffset=4,
 ExpandableTypes={},ExpandableProps={},FullNameFrame=Instance.new("Frame"),FullNameFrameAttach={Disable=function() end}}
Properties.ViewLayout=View.Layout(viewList)
local paints=0
function Properties.DisplayProp() paints+=1 end
function Properties.NewPropEntry(i)
 local gui=Instance.new("TextButton",propsFrame) local elems={}
 for _,name in ipairs({"NameFrame","PropName","ValueFrame","Expand","ValueBox","RightButton","EditAttributeButton","ToggleAttributes","RowButton","EmptyAttributes","TagRemove"}) do elems[name]=Instance.new("TextLabel",gui) end
 elems.SoundPreview={ControlButton={Icon={},Activated=signal()},InputBegan=signal(),
  TimeLine={AbsolutePosition=Vector2.new(45,2),AbsoluteSize=Vector2.new(211,17)}}
 elems.SoundPreviewSlider=Instance.new("Frame",gui)
 return {Gui=gui,GuiElems=elems}
end
'''+props[props.index('\tlocal function getWindowSize()'):props.index('\n\tProperties.MakeSubProp = function')]+'\nProperties.Window=window\nlocal Apps={PropertySoundPreview=(function()\n'+preview+'\nend)().Main()}\n'+props[props.index('\tlocal soundPreview = Apps.PropertySoundPreview'):props.index('\n\tProperties.IgnoreProps =')]+props[props.index('\tlocal function disconnectPropertyRow('):props.index('\n\tProperties.SetProp = function')]+r'''
Properties.Refresh()
assert(propEntries[1].Gui.Size.Y.Offset==26 and propEntries[2].Gui.Size.Y.Offset==21 and propEntries[3].Gui.Size.Y.Offset==24)
assert(propEntries[2].Gui.Position.Y.Offset==26 and propEntries[3].Gui.Position.Y.Offset==47,"production renderer stacks different heights without gaps")
Properties.ScrollOffset=27 Properties.Refresh()
assert(Properties.Index==1 and propEntries[1].BoundProperty==viewList[2] and propEntries[1].Gui.Position.Y.Offset==-1,"partial first row retains the correct property binding")
local previous=paints Properties.Refresh(true) assert(paints==previous,"layout-only refresh retains value bindings")
local firstSize=propEntries[1].Gui.Size
Properties.Refresh(true,30)
assert(rawequal(firstSize,propEntries[1].Gui.Size) and propEntries[1].Gui.Position.Y.Offset==-4,
 "partial scrolling only repositions retained rows")
Properties.Refresh(true,47)
assert(propEntries[1].BoundProperty==viewList[3] and propEntries[1].Gui.Position.Y.Offset==0,
 "newly visible rows still update their bindings")
Properties.ScrollOffset=27 Properties.Refresh(true)
propsFrame.Size=UDim2.fromOffset(240,22) Properties.Refresh(true)
assert(#propEntries<=3 and propEntries[1].Gui.Size.X.Scale==1,"narrow and short viewports keep bounded rows")
Properties.ScrollOffset=100000 Properties.Refresh()
assert(propEntries[#propEntries].BoundProperty==viewList[#viewList],"bottom endpoint includes the last property")
Settings.Properties.ScaleType=0
local toolbarHeight=View.ToolbarHeight+View.HeaderHeight
main.Size=UDim2.fromOffset(260,toolbarHeight+Properties.ViewLayout.Total-1)
local priorIndex=instMT.__index
instMT.__index=function(item,key)
 if (item==propsFrame or item==main) and key=="AbsoluteSize" then return Vector2.new(1,1) end
 return priorIndex(item,key)
end
Properties.UpdateView()
assert(scrollV.Gui.Visible and scrollH.Gui.Visible and corner.Visible,"a vertical rail can force the horizontal rail")
assert(viewportWidth==244 and viewportHeight==Properties.ViewLayout.Total-17)
assert(scrollV.TrackLength==viewportHeight-32 and scrollH.TrackLength==viewportWidth-32)
main.Size=UDim2.fromOffset(250,toolbarHeight+Properties.ViewLayout.Total)
Properties.UpdateView()
assert(not scrollV.Gui.Visible and not scrollH.Gui.Visible and not corner.Visible,"exactly fitting content clears both rails")
main.Size=UDim2.fromOffset(245,toolbarHeight+Properties.ViewLayout.Total+5)
Properties.UpdateView()
assert(scrollV.Gui.Visible and scrollH.Gui.Visible,"a horizontal rail can force the vertical rail")
Settings.Properties.ScaleType=1
main.Size=UDim2.fromOffset(340,toolbarHeight+Properties.ViewLayout.Total)
Properties.UpdateView()
Properties.Refresh(true)
assert(#propEntries==#viewList and Properties.Index==0,"rows and scroll clamping use the applied panel size while AbsoluteSize lags")
instMT.__index=priorIndex
do
 local oldNew,oldRun,oldWait,oldIcons=Instance.new,service.RunService,Lib.FastWait,Main.MiscIcons.DisplayByKey
 local frames=signal()
 local listeners,waits=0,0
 service.RunService={RenderStepped={Connect=function(_,fn)
  listeners+=1
  local connection=frames:Connect(fn)
  return {Disconnect=function() listeners-=1 connection:Disconnect() end}
 end}}
 Lib.FastWait=function() waits+=1 coroutine.yield() end
 Main.MiscIcons.DisplayByKey=function(_,icon,key) icon.Key=key end
 Instance.new=function(class,...)
  if class~="Sound" then return oldNew(class,...) end
  local s=oldNew("Sound")
  s.TimePosition,s.TimeLength,s.Playing,s.IsLoaded=0,10,false,true
  s.Resumed,s.Paused,s.Ended,s.Stopped,s.Loaded=signal(),signal(),signal(),signal(),signal()
  function s:Play() self.Playing=true self.TimePosition=0 end
  function s:Resume() self.Playing=true self.Resumed:Fire() end
  function s:Stop() self.Playing=false self.TimePosition=0 self.Stopped:Fire() end
  function s:Pause() self.Playing=false self.Paused:Fire() end
  return s
 end
 local original=viewList[2]
 Properties.SoundPreviewProp={Class="Sound",Name="Preview",ValueType={Name="SoundPlayer"},Tags={}}
 viewList[2]=Properties.SoundPreviewProp
 Properties.Refresh()
 local sound=oldNew("Sound")
 sound.SoundId,sound.PlaybackSpeed,sound.Volume="Sample",1,.5
 sound.TimePosition,sound.Playing=3,false
 local selectedSound=sound
 function Properties.FindFirstObjWhichIsA(class)
  assert(class=="Sound")
  return selectedSound
 end
 Properties.SetSoundPreview(sound)
 local playback=Properties.PreviewSound
 local preview=Properties.GetSoundPreviewEntry()
 assert(preview==propEntries[2] and playback.Playing and listeners==1 and waits==0,"a visible sound owns one frame listener")
 Properties.SetSoundPreview(sound,true)
 assert(listeners==1,"scrubbing cannot duplicate the playback listener")
 playback.TimePosition=5
 frames:Fire()
 assert(preview.GuiElems.SoundPreviewSlider.Position.X.Scale==.5)
 main.Size=UDim2.fromOffset(340,toolbarHeight+35)
 Properties.UpdateView()
 Properties.ScrollOffset=60
 Properties.Refresh(true)
 assert(playback.Playing and listeners==0 and not Properties.GetSoundPreviewEntry(),"scrolling offscreen stops slider updates only")
 playback.TimePosition=7
 Properties.ScrollOffset=0
 Properties.Refresh(true)
 assert(listeners==1 and Properties.GetSoundPreviewEntry().GuiElems.SoundPreviewSlider.Position.X.Scale==.7)
 SuspendPropertyRows()
 assert(listeners==0 and playback.Playing and not Properties.GetSoundPreviewEntry(),"hidden sound preview releases its listener")
 Properties.Refresh()
 assert(listeners==1)
 Properties.SetSoundPreview(false)
 assert(not playback.Playing and listeners==0 and Properties.GetSoundPreviewEntry().GuiElems.SoundPreview.ControlButton.Icon.Key=="Play")
 Properties.SetSoundPreview(sound)
 playback.Playing=false
 playback.Ended:Fire()
 assert(listeners==0 and Properties.GetSoundPreviewEntry().GuiElems.SoundPreviewSlider.Position.X.Scale==0)
 local controls=Properties.GetSoundPreviewEntry().GuiElems.SoundPreview
 local toggle=controls.ControlButton.Activated
 local icon=controls.ControlButton.Icon
 local slider=Properties.GetSoundPreviewEntry().GuiElems.SoundPreviewSlider
 local function checkHandle(held)
  local c=slider.BackgroundColor3
  if held then
   assert(c.R==51/255 and c.G==95/255 and c.B==1,"pressed handle turns Studio blue")
  else
   assert(c.R==53/255 and c.G==55/255 and c.B==65/255,"handle returns to idle color")
  end
 end
 checkHandle(false)
 local input=service.UserInputService
 local mouse=Enum.UserInputType.MouseButton1
 local touch=Enum.UserInputType.Touch
 local function point(kind,x)
  return {UserInputType=kind,Position=Vector2.new(x,10)}
 end
 assert(icon.Key=="Play" and playback.TimePosition==0)
 controls.TimeLine.AbsoluteSize=Vector2.new(84,17)
 controls.InputBegan:Fire(point(mouse,50))
 checkHandle(true)
 assert(slider.Position==UDim2.fromScale(0,0))
 input.InputChanged:Fire(point(Enum.UserInputType.MouseMovement,128))
 assert(slider.Position==UDim2.fromScale(1,0),"handle stays inset at right endpoint")
 input.WindowFocusReleased:Fire()
 checkHandle(false)
 assert(slider.Position==UDim2.fromScale(0,0))
 controls.TimeLine.AbsoluteSize=Vector2.new(211,17)
 toggle:Fire()
 assert(icon.Key=="Pause" and playback.Playing and listeners==1)
 playback.TimePosition=10
 playback.Ended:Fire()
 frames:Fire()
 assert(icon.Key=="Play" and slider.Position.X.Scale==0 and playback.TimePosition==0 and listeners==0,
  "Ended wins even when Playing is still true in the callback")
 assert(not playback.Playing)
 toggle:Fire()
 playback.TimePosition=10
 playback.IsLoaded=true
 playback.Playing=false
 frames:Fire()
 assert(icon.Key=="Play" and playback.TimePosition==0 and listeners==0,"a missed finish event self-corrects on the next frame")
 toggle:Fire()
 playback.TimePosition=4
 frames:Fire()
 controls.InputBegan:Fire(point(mouse,41))
 toggle:Fire()
 assert(not playback.Playing and playback.TimePosition==4 and slider.Position.X.Scale==.4,
  "pressing the play button does not seek to the start")
 toggle:Fire()
 assert(playback.Playing and playback.TimePosition==4)
 controls.InputBegan:Fire(point(mouse,130))
 checkHandle(true)
 assert(not playback.Playing and listeners==0 and icon.Key=="Pause")
 input.InputChanged:Fire(point(Enum.UserInputType.MouseMovement,200))
 assert(slider.Position.X.Scale==.75 and playback.TimePosition==4,"dragging previews a position without repeatedly seeking")
 input.InputEnded:Fire(point(mouse,200))
 checkHandle(false)
 assert(playback.Playing and playback.TimePosition==7.5 and listeners==1,"release commits once and resumes")
 toggle:Fire()
 local finger=point(touch,100)
 controls.InputBegan:Fire(finger)
 input.InputChanged:Fire(point(touch,207))
 input.InputEnded:Fire(point(touch,100))
 checkHandle(true)
 assert(slider.Position.X.Scale==.25 and playback.TimePosition==7.5,"a second touch cannot move or finish the first")
 finger.Position=Vector2.new(175,10)
 input.InputEnded:Fire(finger)
 checkHandle(false)
 assert(not playback.Playing and playback.TimePosition==6.25 and icon.Key=="Play" and listeners==0)
 toggle:Fire()
 controls.InputBegan:Fire(point(mouse,70))
 input.WindowFocusReleased:Fire()
 input.InputChanged:Fire(point(Enum.UserInputType.MouseMovement,99))
 checkHandle(false)
 assert(playback.Playing and playback.TimePosition==6.25 and slider.Position.X.Scale==.625,"focus loss cancels the seek")
 controls.InputBegan:Fire(point(mouse,78))
 input.InputChanged:Fire(point(Enum.UserInputType.MouseMovement,300))
 input.InputEnded:Fire(point(mouse,300))
 assert(not playback.Playing and icon.Key=="Play" and slider.Position.X.Scale==0,"reaching the end doesn't autoplay again")
 playback.TimeLength=0
 controls.InputBegan:Fire(point(mouse,150))
 input.InputEnded:Fire(point(mouse,150))
 assert(slider.Position.X.Scale==.5 and playback.TimePosition==0)
 playback.TimeLength=12
 playback.Loaded:Fire()
 assert(playback.TimePosition==6 and not playback.Playing,"seeking before load is applied when the duration arrives")
 toggle:Fire()
 sound.Volume=.2
 sound.PlaybackSpeed=1.5
 sound:GetPropertyChangedSignal("Volume"):Fire()
 sound:GetPropertyChangedSignal("PlaybackSpeed"):Fire()
 assert(playback.Volume==.2 and playback.PlaybackSpeed==1.5)
 assert(sound.TimePosition==3 and not sound.Playing,"preview actions leave the selected sound alone")
 controls.InputBegan:Fire(point(mouse,90))
 local other=oldNew("Sound")
 other.SoundId,other.PlaybackSpeed,other.Volume="Sample",1,.6
 selectedSound=other
 soundPreview.Select(other)
 checkHandle(false)
 input.InputEnded:Fire(point(mouse,90))
 assert(playback.Destroyed and not Properties.PreviewSound and icon.Key=="Play" and listeners==0)
 toggle:Fire()
 local fresh=Properties.PreviewSound
 playback.Ended:Fire()
 assert(fresh~=playback and fresh.Playing and icon.Key=="Pause" and listeners==1,"stale events cannot stop a new preview")
 other.SoundId="Changed"
 other:GetPropertyChangedSignal("SoundId"):Fire()
 assert(fresh.Destroyed and listeners==0 and slider.Position.X.Scale==0 and icon.Key=="Play")
 toggle:Fire()
 local hidden=Properties.PreviewSound
 SuspendPropertyRows()
 hidden.Ended:Fire()
 Properties.Refresh()
 assert(listeners==0 and Properties.GetSoundPreviewEntry().GuiElems.SoundPreview.ControlButton.Icon.Key=="Play",
  "a preview ending offscreen doesn't restore a stale pause icon")
 other.Destroying:Fire()
 assert(hidden.Destroyed and not Properties.PreviewSound)
 other.SoundId=""
 Properties.SetSoundPreview(other)
 assert(not Properties.PreviewSound and listeners==0,"empty IDs do not create players")
 local oldProvider,createSound=service.ContentProvider,Instance.new
 local statuses=signal()
 local status=Enum.AssetFetchStatus.Loading
 service.ContentProvider={
  GetAssetFetchStatusChangedSignal=function() return statuses end,
  GetAssetFetchStatus=function() return status end,
 }
 Instance.new=function(class,...)
  local s=createSound(class,...)
  if class=="Sound" then s.IsLoaded=false s.TimeLength=0 end
  return s
 end
 other.SoundId="Loading"
 Properties.SetSoundPreview(other)
 local loading=Properties.PreviewSound
 local button=Properties.GetSoundPreviewEntry().GuiElems.SoundPreview.ControlButton.Icon
 assert(loading and button.Key=="Pause" and listeners==0,"a loading preview never polls each frame")
 statuses:Fire(Enum.AssetFetchStatus.Failure)
 assert(loading.Destroyed and listeners==0 and button.Key=="Play","asset errors reset playback")
 status=Enum.AssetFetchStatus.TimedOut
 Properties.GetSoundPreviewEntry().GuiElems.SoundPreview.ControlButton.Activated:Fire()
 assert(Properties.PreviewSound and Properties.PreviewSound.Playing,"a cached timeout cannot prevent a fresh click from starting playback")
 statuses:Fire(Enum.AssetFetchStatus.TimedOut)
 assert(not Properties.PreviewSound and listeners==0 and button.Key=="Play","a new timeout resets the preview")
 status=Enum.AssetFetchStatus.Loading
 Properties.SetSoundPreview(other)
 local ready=Properties.PreviewSound
 ready.IsLoaded=true ready.TimeLength=2 ready.Loaded:Fire()
 assert(listeners==1 and ready.Playing and button.Key=="Pause","late loads start the slider listener")
 ready.Ended:Fire()
 assert(listeners==0 and button.Key=="Play")
 soundPreview.Reset()
 service.ContentProvider=oldProvider
 print("PASS: sound preview early Ended, replay, mouse/touch scrubbing, late load, source changes and cleanup")
 viewList[2]=original
 main.Size=UDim2.fromOffset(340,toolbarHeight+Properties.ViewLayout.Total)
 Properties.UpdateView()
 Properties.Refresh()
 Instance.new,service.RunService,Lib.FastWait,Main.MiscIcons.DisplayByKey=oldNew,oldRun,oldWait,oldIcons
 print("PASS: sound preview playback, seeking, scrolling, suspension, pause and end cleanup")
end
local original=viewList[2]
viewList[2]={SpecialRow="Plugin",Class="Plugin/a",Name="Count",PluginText="Count: 3",Tags={}}
Properties.Refresh()
local cells=propEntries[2].GuiElems
assert(cells.EmptyAttributes.Visible and cells.EmptyAttributes.Text=="Count: 3" and not cells.TagRemove.Visible)
viewList[2]=original
Properties.Refresh()
assert(not cells.EmptyAttributes.Visible and cells.NameFrame.Visible)
table.clear(viewList) Properties.ViewLayout=View.Layout(viewList) Properties.Refresh()
assert(#propEntries==0 and not inputBox.Visible,"cleared selection removes rows and the active editor")
local funcs={}
'''+lib[lib.index('\t\tfuncs.SetTitleBarHeight = function'):lib.index('\n\t\tfuncs.SetResizeHandleStyle = function')]+lib[lib.index('\t\tfuncs.SetMinimized = function'):lib.index('\n\t\tfuncs.Resize = function',lib.index('\t\tfuncs.SetMinimized = function'))]+r'''
Lib.PanelAsset=function(name) return name end
local w={SizeX=340,SizeY=300,Minimized=false,OnMinimize=signal(),OnRestore=signal(),GuiElems={}}
for _,name in ipairs({"Main","TopBar","Content","ResizeControls","Close","Minimize"}) do w.GuiElems[name]=Instance.new("Frame") end
local icon=Instance.new("ImageLabel",w.GuiElems.Minimize) icon.Name="ImageLabel"
funcs.SetTitleBarHeight(w,24)
assert(w.GuiElems.TopBar.Size.Y.Offset==24 and w.GuiElems.Content.Position.Y.Offset==24 and w.GuiElems.Content.Size.Y.Offset==-24)
assert(w.GuiElems.Close.Position.Y.Offset==4,"header buttons remain centered")
funcs.SetMinimized(w,true,3) assert(w.GuiElems.Main.Size.Y.Offset==24)
funcs.SetMinimized(w,false,3) assert(w.GuiElems.Main.Size.Y.Offset==300)
print("PASS: real Properties typed-row rendering, pixel scrolling, pool rebinding, empty selection, header geometry and minimize/restore")
'''
program+='\nlocal splitterModule=(function()\n'+(ROOT/'src/Apps/Properties/Components/PropertyColumnSplitter.lua').read_text()+'\nend)()\n'+r'''
service.RunService={RenderStepped=signal()}
service.UserInputService.WindowFocusReleased=signal()
local activeCursor=false
Lib.Window={BindSplitterCursor=function() return {Begin=function() activeCursor=true end,End=function() activeCursor=false end} end}
splitterModule.InitDeps({Main=Main,Lib=Lib,service=service,createSimple=createSimple})
local parent=Instance.new("Frame") parent.Size=UDim2.fromOffset(340,100)
local changes,ratio,enabled=0,.5,true
local splitter=splitterModule.Main().Create({Parent=parent,Enabled=function() return enabled end,Change=function(value) changes+=1 ratio=value end})
splitter:Layout(170,true)
splitter.Gui.InputBegan:Fire({UserInputType=Enum.UserInputType.MouseButton1,Position=Vector2.new(170,10)})
for i=1,1000 do service.UserInputService.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Position=Vector2.new(170+i*.1,10)}) end
assert(changes==0 and activeCursor,"splitter input is coalesced and retains the native drag cursor")
service.RunService.RenderStepped:Fire()
assert(changes==1 and ratio==260/340,"one update per frame, with room retained for both columns")
service.UserInputService.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Position=Vector2.new(210,10)})
service.UserInputService.InputEnded:Fire({UserInputType=Enum.UserInputType.MouseButton1})
assert(changes==2 and ratio==210/340 and not activeCursor,"release flushes the final ratio and restores cursor")
local touch={UserInputType=Enum.UserInputType.Touch,Position=Vector2.new(210,10)}
splitter.Gui.InputBegan:Fire(touch)
local other={UserInputType=Enum.UserInputType.Touch,Position=Vector2.new(300,10)}
splitter.Gui.InputBegan:Fire(other)
service.UserInputService.InputEnded:Fire(other)
assert(activeCursor,"a second finger cannot take or release a splitter drag")
touch.Position=Vector2.new(180,10) service.UserInputService.InputChanged:Fire(touch)
service.UserInputService.WindowFocusReleased:Fire()
assert(ratio==180/340 and not activeCursor,"focus loss stops a touch drag")
enabled=false splitter.Gui.InputBegan:Fire(touch) assert(not activeCursor)
Main.Shutdown() assert(splitter.Gui.Destroyed,"shutdown owns the splitter and pending frame work")
print("PASS: production column splitter mouse/touch, 1000-to-one input coalescing, bounds, release, focus loss and teardown")
'''
program += r"""
do
local inputProp, inputSelection
local Properties = {}
local Explorer = {Selection={List={{}}}}
local isa = function() return true end
local writes = 0
function Properties.SetProp() writes += 1 end
function Properties.Refresh() end
""" + props[props.index('\tProperties.SelectObject ='):props.index('\n\tProperties.DisplayProp =')] + r"""
inputProp = {ValueType={Category="Class", Name="Instance"}}
inputSelection = Explorer.Selection.List
Explorer.Selection.List = {{}}
assert(not Properties.SelectObject({}) and writes == 0, "a stale picker must not write to the new selection")
inputSelection = Explorer.Selection.List
assert(Properties.SelectObject({}) and writes == 1, "a picker still writes to its current selection")
end
"""
program += r"""
do
local prop={IsAttribute=true,AttributeName="Level",Name="ATTR_Level",ValueType={Name="double"}}
local viewList={prop}
local label=Instance.new("TextLabel",Instance.new("Frame"))
local propEntries={{GuiElems={PropName=label}}}
local Explorer={Selection={List={{Obj=Instance.new("Part")}}}}
local Properties={Index=0,AttributeContext=Lib.ContextMenu.new(),DefaultPropValue={double=0}}
local writes=0
function Properties.SetProp() writes+=1 end
function Properties.ShowExplorerProps() end
""" + props[props.index('\tProperties.CancelAttributeRename ='):props.index('\n\tProperties.DisplayAddAttributeWindow =')] + r"""
Properties.DisplayAttributeContext(prop)
local delete=Properties.AttributeContext.Items[2].OnClick
Properties.BeginAttributeRename(prop)
local box=Properties.AttributeRename.Box
box.Text="Renamed"
Explorer.Selection.List={{Obj=Instance.new("Part")}}
box.FocusLost:Fire(true)
assert(not Properties.AttributeRename and label.Visible and writes==0,"late rename must not target the new selection")
viewList[1]=table.clone(prop)
delete()
assert(writes==0,"a stale Delete action cannot remove a same-named attribute from the next selection")
Properties.DisplayAttributeContext(viewList[1])
Properties.AttributeContext.Items[2].OnClick()
assert(writes==1,"a current Delete action still works")
print("PASS: stale inline attribute rename and delete actions")
end
"""
program += r"""
do
local Properties = {ConflictSubProps={}, ConflictIgnore={}, TypeNameConvert={},CollapsedCategories={},IgnoreProps={}}
local window
local inputSelection, inputProp
local Explorer = {Selection={List={}}}
local viewList = {}
local props, indexableProps, autoUpdateObjs = {}, {}, {}
""" + loader[loader.index('\t\tlocal categoryOrderMap = {'):loader.index('\n\t\tfor _, class in pairs(api.Classes)',loader.index('\t\tlocal categoryOrderMap = {'))] + r"""
local categoryOrder=categoryOrderMap
local API = {Classes={}}
for _, entry in {{"Instance"}, {"BasePart","Instance"}, {"Part","BasePart"}, {"MeshPart","BasePart"}, {"Folder","Instance"}} do
 API.Classes[entry[1]] = {Name=entry[1], Superclass=API.Classes[entry[2]]}
end
local Settings={Properties={ShowAttributes=true,MaxAttributes=10,MaxConflictCheck=50}}
local game={GetAttributes=function(obj) return obj.Attributes end}
local getAttribute=function(obj,name) return obj.Attributes[name] end
local service={CollectionService={GetTags=function(_, obj) return obj.Tags end}}
local Apps={ReflectionService={IsVisible=function() return true end}}
Apps.PropertyVisibility=(function()
""" + visibility + r"""
end)().Main()
Apps.PropertySchema=(function()
""" + schema + r"""
end)().Main()
""" + props[props.index('\tProperties.GetIndexableProps ='):props.index('\n\tProperties.FindFirstObjWhichIsA =')] + r"""
local readIndexable=Properties.GetIndexableProps
function Properties.Update() end
function Properties.Refresh() end
function Properties.GetIndexableProps(_, class)
 return {{Name="Setting", Class=class.Name, Tags={}, ValueType={Name="number"}, Category="Data"}}
end
""" + props[props.index('\tProperties.ComputeConflicts ='):props.index('\n\tlocal function getWindowSize()')] + r"""
do
 local Properties=setmetatable({ExpandableProps={},NameWidthCache={},SearchText="",EntryOffset=4,EntryIndent=20,
  SoundPreviewProp={Name="Preview",Category="Data",Class="Sound",ValueType={Name="SoundPlayer"}}},{__index=Properties})
 local expanded={CAT_Asset=true,CAT_Emitter=true,["Sound.AudioContent"]=true,["Sound.SoundId"]=true}
 local View={Layout=function() return {} end}
 local inputProp,valueEditors
 service.TextService={}
 function Properties.UpdateView() end
""" + props[props.index('\tProperties.GetExpandedProps ='):props.index('\n\tlocal createPropertyRow =')] + props[props.index('\tProperties.Update = function()'):props.index('\n\tProperties.NewPropEntry =')] + r"""
 local outer=getmetatable(Properties).__index
 local saved, savedUpdate=outer.GetIndexableProps,outer.Update
 outer.ExpandableProps=Properties.ExpandableProps
 outer.Update=Properties.Update
 API.Classes.Sound={Name="Sound"}
 assert(categoryOrder.Asset==nil and categoryOrder.Emitter==nil)
 local soundProps={}
 local function visible(name)
  for _,row in viewList do
   if row.CategoryName==name or row.Name==name then return true end
  end
  return false
 end
 for _,name in {"SoundId","TimeLength","IsLoaded","AudioContent","RollOffMode","LoopRegion"} do
  table.insert(soundProps,{Name=name,Class="Sound",ValueType={Name="Content"},Tags={},
   Category=name=="RollOffMode" and "Emitter" or name=="LoopRegion" and "Regions" or "Asset"})
 end
 table.insert(soundProps,{Name="PlaybackRegion",Class="Sound",ValueType={Name="NumberRange"},Tags={},Category="Regions"})
 outer.GetIndexableProps=function() return soundProps end
 local function sound(enabled)
  local events=signal()
  return {ClassName="Sound",Attributes={},Tags={},PlaybackRegionsEnabled=enabled,Events=events,
   GetPropertyChangedSignal=function(_,key) assert(key=="PlaybackRegionsEnabled") return events end}
 end
 local first=sound(false)
 Explorer.Selection.List={{Obj=first}}
 outer.ShowExplorerProps()
 assert(viewList[1].CategoryName=="Asset" and viewList[2].Name=="AudioContent")
 assert(viewList[3].Name=="Preview" and viewList[3].Depth==2 and viewList[4].Name=="IsLoaded")
 assert(viewList[5].Name=="TimeLength" and viewList[6].CategoryName=="Emitter")
 assert(not visible("Regions") and not visible("LoopRegion") and not visible("PlaybackRegion"))
 assert(#first.Events.handlers==1,"two region rows share one listener")
 first.PlaybackRegionsEnabled=true
 first.Events:Fire()
 flushTasks()
 assert(visible("Regions") and visible("LoopRegion") and visible("PlaybackRegion"))
 expanded.CAT_Regions=false
 first.PlaybackRegionsEnabled=false
 first.Events:Fire()
 flushTasks()
 assert(not visible("Regions"))
 first.PlaybackRegionsEnabled=true
 first.Events:Fire()
 flushTasks()
 assert(visible("Regions") and not visible("LoopRegion"),"collapsed state survives a hide and show")
 expanded.CAT_Regions=true
 first.PlaybackRegionsEnabled=false
 first.Events:Fire()
 local second=sound(true)
 Explorer.Selection.List={{Obj=first},{Obj=second}}
 outer.ShowExplorerProps()
 flushTasks()
 assert(visible("PlaybackRegion"),"one applicable sound keeps the row available")
 second.PlaybackRegionsEnabled=false
 second.Events:Fire()
 flushTasks()
 assert(not visible("Regions"))
 Properties.SearchText="region"
 Properties.Update()
 assert(not visible("LoopRegion") and not visible("Regions"))
 Settings.Properties.ShowHidden=true
 outer.ShowExplorerProps()
 assert(visible("Regions") and visible("PlaybackRegion"))
 Settings.Properties.ShowHidden=false
 Properties.SearchText=""
 Explorer.Selection.List={{Obj=first}}
 outer.ShowExplorerProps()
 assert(not visible("Regions"))
 print("PASS: Sound visibility, category collapse, search, Show Hidden and mixed selections")
 expanded["Sound.AudioContent"]=false
 Properties.Update()
 assert(viewList[3].Name=="IsLoaded")
 table.remove(soundProps,4)
 outer.ShowExplorerProps()
 assert(viewList[3].Name=="SoundId" and viewList[4].Name=="Preview")
 outer.GetIndexableProps,outer.Update=saved,savedUpdate
 Explorer.Selection.List={}
end
do
 local outer=Properties
 local saved=outer.GetIndexableProps
 outer.GetIndexableProps=readIndexable
 local calls,lookups=0,0
 local function mockProperty(name,category,kind)
  return {Name=name,Owner="FutureClass",Display={Category=category},Permits={Read=true,Write=true},
   Type=kind or {EngineType="float",ScriptType="number"}}
 end
 local entries={}
 for _,category in {"Zeta","Part","Data","Transform","Pivot","Behavior","Appearance","Collision","Alpha"} do
  table.insert(entries,mockProperty(category.."Value",category))
 end
 local enum=mockProperty("Mode","  Alpha ",{EnumType="Material",ScriptType="EnumItem"})
 enum.Permits.Write=nil
 local obsolete=mockProperty("Old","Data")
 obsolete.Display.DeprecationMessage="Use New"
 local denied=mockProperty("Denied","Data")
 denied.Permits.Read=nil
 local inherited=mockProperty("BaseValue","Data")
 inherited.Owner="TestBase"
 for _,entry in {enum,obsolete,denied,inherited,enum,mockProperty("Target","Alpha",{InstanceType="BasePart",ScriptType="Instance"})} do
  table.insert(entries,entry)
 end
 local original={Name="BaseValue",Class="TestBase",Category="Data",Tags={},ValueType={Name="string",Category="Primitive"}}
 API.Classes.TestBase={Name="TestBase",Properties={original}}
 service.ReflectionService={
  GetClass=function(_,name)
   lookups+=1
   if name=="FutureClass" then return {Name=name,Superclass="TestBase"} end
  end,
  GetPropertiesOfClass=function(_,name,filter)
   calls+=1
   assert(filter.ExcludeInherited)
   if name=="TestBase" then error("service unavailable for class") end
   return entries
  end,
 }
 Explorer.Selection.List={{Obj={ClassName="FutureClass",Tags={"Tag"},Attributes={Flag=true}}}}
 local function check()
  outer.ShowExplorerProps()
  local names,groups,byName={},{},{}
  for _,prop in props do
   if groups[#groups]~=prop.Category then table.insert(groups,prop.Category) end
   assert(not byName[prop.Name])
   byName[prop.Name]=prop
   table.insert(names,prop.Name)
  end
  assert(table.concat(groups,",")=="Appearance,Data,Transform,Pivot,Behavior,Collision,Part,Alpha,Zeta,Tags,Attributes")
  assert(names[2]=="BaseValue" and names[3]=="DataValue" and byName.BaseValue==original)
  assert(byName.Mode.Tags.ReadOnly and byName.Mode.ValueType.Name=="Material" and byName.Mode.ValueType.Category=="Enum")
  assert(byName.Target.ValueType.Category=="Class" and byName.Target.ValueType.Name=="BasePart")
  assert(byName.PartValue.ValueType.Name=="float" and not byName.Denied)
  return byName
 end
 assert(not check().Old)
 Settings.Properties.ShowDeprecated=true
 assert(check().Old)
 Settings.Properties.ShowDeprecated=false
 assert(calls==2 and lookups==1,"reflection and fallback are cached by declaring class")
 outer.GetIndexableProps=saved
 service.ReflectionService=nil
 Explorer.Selection.List={}
 local function dump(name)
  return {Name=name,Class="MeshPart",Tags={},Category="Data",ValueType={Name="string",Category="Primitive"}}
 end
 local mesh,partial,blocked,stale=dump("MeshId"),dump("Partial"),dump("Blocked"),dump("Changed")
 local cls={Name="MeshPart",Properties={mesh,partial,blocked,stale}}
 local changed={Name="Changed",Owner="MeshPart",Type={ScriptType="boolean"},Permits={Read=true},Display={Category="New"}}
 local records={{Name="MeshId",Permits={Read=true,Write=true}}, {Name="Partial"}, {Name="Blocked",Permits={}}, changed}
 local provider={ReflectionService={GetPropertiesOfClass=function() return records end}}
 local schema=Apps.PropertySchema
 local live=schema.GetReadableProperties({},cls,{},provider)
 assert(#live==3 and live[1].Tags.Hidden and live[2]==partial and live[3].ValueType.Name=="bool")
 assert(live[3].Category=="New" and live[3].Tags.ReadOnly and not mesh.Tags.Hidden)
 assert(stale.ValueType.Name=="string" and stale.Category=="Data" and not stale.Tags.ReadOnly)
 records=nil
 assert(#schema.GetReadableProperties({},cls,{},provider)==4)
 assert(#schema.GetReadableProperties({},cls,{Blocked=true},{})==3)
 print("PASS: reflected classes, typed properties, inherited fallback, priority groups and visibility")
end
do
 local changes=0
 local function object(values)
  local events={}
  function values:GetPropertyChangedSignal(name)
   if not events[name] then events[name]=signal() end
   return events[name]
  end
  function values:set(name,value)
   self[name]=value
   self:GetPropertyChangedSignal(name):Fire()
  end
  return values
 end
 local audio=object({AcousticSimulationEnabled=false})
 local visibility=Apps.PropertyVisibility.Create({SoundService=audio},function() changes+=1 end)
 local function bind(class,items,fields)
  visibility.Clear()
  local props={}
  for _,name in fields do table.insert(props,{Class=class,Name=name}) end
  visibility.Bind(props,{[class]=items})
  return function(i) return not visibility.Hidden[props[i]] end
 end
 local h=object({UseJumpPower=false})
 local visible=bind("Humanoid",{h},{"JumpHeight","JumpPower","Health"})
 assert(visible(1) and not visible(2) and visible(3))
 h:set("UseJumpPower",true)
 h:set("UseJumpPower",false)
 h:set("UseJumpPower",true)
 flushTasks()
 assert(changes==1 and not visible(1) and visible(2))
 h:set("UseJumpPower",false)
 local image=object({ScaleType="Tile"})
 visible=bind("ImageButton",{image},{"SliceCenter","SliceScale","TileSize"})
 flushTasks()
 assert(changes==1 and visible(3) and not visible(1) and not visible(2))
 image:set("ScaleType","Slice")
 flushTasks()
 assert(changes==2 and not visible(3) and visible(1) and visible(2))
 local hinge=object({ActuatorType="Motor",LimitsEnabled=false})
 visible=bind("HingeConstraint",{hinge},{"UpperAngle","TargetAngle","AngularVelocity"})
 assert(not visible(1) and not visible(2) and visible(3))
 hinge:set("ActuatorType","Servo")
 hinge:set("LimitsEnabled",true)
 flushTasks()
 assert(visible(1) and visible(2) and not visible(3))
 local a=object({LimitsEnabled=false,TwistLimitsEnabled=true})
 local b=object({LimitsEnabled=true,TwistLimitsEnabled=false})
 visible=bind("BallSocketConstraint",{a,b},{"TwistLimitsEnabled","TwistUpperAngle"})
 assert(visible(1) and not visible(2),"conditions must hold on the same object")
 b:set("TwistLimitsEnabled",true)
 flushTasks()
 assert(visible(2))
 visible=bind("AudioListener",{object({})},{"AcousticSimulationEnabled"})
 assert(not visible(1))
 audio:set("AcousticSimulationEnabled",true)
 flushTasks()
 assert(visible(1))
 local surface=object({AlwaysOnTop=false,LightInfluence=1,SizingMode="FixedSize"})
 visible=bind("SurfaceGui",{surface},{"CanvasSize","PixelsPerStud","Brightness"})
 assert(visible(1) and not visible(2) and not visible(3))
 surface:set("SizingMode","PixelsPerStud")
 surface:set("LightInfluence",0.99)
 flushTasks()
 assert(not visible(1) and visible(2) and visible(3))
 surface:set("AlwaysOnTop",true)
 flushTasks()
 assert(not visible(3))
 local flex=object({FlexMode="Grow"})
 visible=bind("UIFlexItem",{flex},{"GrowRatio","ShrinkRatio"})
 assert(not visible(1) and not visible(2))
 flex:set("FlexMode","Custom")
 flushTasks()
 assert(visible(1) and visible(2))
 local filter=object({FilterType="LowShelf"})
 visible=bind("AudioFilter",{filter},{"Gain","Q"})
 assert(visible(1) and not visible(2))
 filter:set("FilterType","Bandpass")
 flushTasks()
 assert(not visible(1) and visible(2))
 filter:set("FilterType","Lowpass6dB")
 flushTasks()
 assert(not visible(1) and not visible(2))
 local first=object({DetailEnabled=true,WarpEnabled=false,FlipbookLayout="Custom",FlipbookMode="OneShot"})
 local second=object({DetailEnabled=false,WarpEnabled=true,FlipbookLayout="None",FlipbookMode="Loop"})
 visible=bind("ParticleEmitter",{first,second},{"DetailContent","WarpContent","DetailWarpStrength","FlipbookFramerate"})
 assert(visible(1) and visible(2) and not visible(3) and not visible(4))
 first:set("WarpEnabled",true)
 first:set("FlipbookMode","Loop")
 flushTasks()
 assert(visible(3) and visible(4))
 local world=object({StreamingEnabled=false,StreamingAdaptiveRadius=false})
 visible=bind("Workspace",{world},{"StreamingMinRadius","StreamingTargetRadius","StreamOutBehavior"})
 assert(not visible(1) and not visible(2) and not visible(3))
 world:set("StreamingEnabled",true)
 flushTasks()
 assert(visible(1) and visible(2) and visible(3))
 world:set("StreamingAdaptiveRadius",true)
 flushTasks()
 assert(visible(1) and not visible(2) and not visible(3))
 local drag=object({ResponseStyle="Geometric",DragStyle="RotateTrackball"})
 local future={Class="DragDetector",Name="NewSetting",Category="Physics Response"}
 local trackball={Class="DragDetector",Name="TrackballRollFactor",Category="Drag"}
 local attr={Class="DragDetector",Name="Custom",Category="Physics Response",IsAttribute=true}
 visibility.Clear()
 visibility.Bind({future,trackball,attr},{DragDetector={drag}})
 assert(visibility.Hidden[future] and not visibility.Hidden[trackball] and not visibility.Hidden[attr])
 drag:set("ResponseStyle","Physical")
 drag:set("DragStyle","TranslateLine")
 flushTasks()
 assert(not visibility.Hidden[future] and visibility.Hidden[trackball])
 local motor={Class="HingeConstraint",Name="NewMotorSetting",Category="Motor"}
 local moved={Class="HingeConstraint",Name="AngularVelocity",Category="Derived"}
 local limit={Class="HingeConstraint",Name="NewLimitSetting",Category="Limits"}
 visibility.Clear()
 visibility.Bind({motor,moved,limit},{HingeConstraint={hinge}})
 assert(visibility.Hidden[motor] and not visibility.Hidden[moved] and not visibility.Hidden[limit])
 hinge:set("ActuatorType","Motor")
 hinge:set("LimitsEnabled",false)
 flushTasks()
 assert(not visibility.Hidden[motor] and not visibility.Hidden[moved] and visibility.Hidden[limit])
 local velocity=object({VelocityConstraintMode="Line",ForceLimitsEnabled=true,ForceLimitMode="PerAxis"})
 local maxForce={Class="LinearVelocity",Name="MaxForce",Category="Limits"}
 local limitMode={Class="LinearVelocity",Name="ForceLimitMode",Category="Limits"}
 visibility.Clear()
 visibility.Bind({maxForce,limitMode},{LinearVelocity={velocity}})
 assert(visibility.Hidden[maxForce] and not visibility.Hidden[limitMode],"specific rules override category defaults")
 local lighting=object({ChildAdded=signal(),ChildRemoved=signal()})
 local atmosphere={ClassName="Atmosphere"}
 function lighting:FindFirstChildOfClass(class) return self.child and self.child.ClassName==class and self.child end
 visible=bind("Lighting",{lighting},{"FogStart","FogEnd","FogColor","Brightness"})
 assert(visible(1) and visible(2) and visible(3))
 lighting.child=atmosphere
 lighting.ChildAdded:Fire(atmosphere)
 flushTasks()
 assert(not visible(1) and not visible(2) and not visible(3) and visible(4))
 lighting.child=nil
 lighting.ChildRemoved:Fire(atmosphere)
 flushTasks()
 assert(visible(1) and visible(2) and visible(3))
 local model=object({})
 visible=bind("Model",{model},{"WorldPivot"})
 assert(visible(1))
 model:set("PrimaryPart",{})
 flushTasks()
 assert(not visible(1))
 model:set("PrimaryPart",nil)
 flushTasks()
 assert(visible(1))
 local imageButton=object({ScaleType="Stretch"})
 visible=bind("ImageButton",{imageButton},{"Image","ImageContent","ImageRectOffset"})
 assert(not visible(1) and visible(2) and visible(3))
 visible=bind("ImageButton",{imageButton},{"Image"})
 assert(visible(1),"do not suppress the only editable asset row")
 local scene=object({})
 visible=bind("Sky",{scene},{"StarCount","MoonAngularSize","SkyboxBackContent"})
 assert(visible(1) and visible(2) and visible(3))
 scene:set("Parent",{ClassName="ViewportFrame"})
 flushTasks()
 assert(not visible(1) and not visible(2) and visible(3))
 local stroke=object({Parent={ClassName="TextLabel"},ApplyStrokeMode="Contextual"})
 visible=bind("UIStroke",{stroke},{"BorderOffset","ZIndex","Color"})
 assert(not visible(1) and not visible(2) and visible(3))
 stroke:set("ApplyStrokeMode","Border")
 flushTasks()
 assert(visible(1) and visible(2))
 stroke:set("ApplyStrokeMode","Contextual")
 stroke:set("Parent",{ClassName="Frame"})
 flushTasks()
 assert(visible(1) and visible(2))
 local base=object({CanCollide=true,TopSurface="Smooth",BottomSurface="Smooth",FrontSurface="Smooth",
  BackSurface="Smooth",LeftSurface="Smooth",RightSurface="Smooth",Changed=signal()})
 visible=bind("BasePart",{base},{"TopSurface","RightSurface","CanQuery","CanTouch"})
 assert(not visible(1) and not visible(2) and not visible(3) and visible(4))
 base.RightSurface="Studs"
 base.CanCollide=false
 base.Changed:Fire("RightSurface")
 base.Changed:Fire("CanCollide")
 flushTasks()
 assert(visible(1) and visible(2) and visible(3))
 local angular=object({RelativeTo="World"})
 local align=object({Mode="OneAttachment"})
 local secondAttachment={Class="Constraint",Name="Attachment1"}
 visibility.Clear()
 visibility.Bind({secondAttachment},{Constraint={angular,align},AngularVelocity={angular},AlignPosition={align}})
 assert(visibility.Hidden[secondAttachment])
 align:set("Mode","TwoAttachment")
 flushTasks()
 assert(not visibility.Hidden[secondAttachment])
 align:set("Mode","OneAttachment")
 angular:set("RelativeTo","Attachment1")
 flushTasks()
 assert(not visibility.Hidden[secondAttachment])
 visibility.Clear()
 visibility.Bind({secondAttachment},{Constraint={angular,align},AngularVelocity={angular},HingeConstraint={align}})
 assert(not visibility.Hidden[secondAttachment],"unrestricted subclass retains the inherited field")
 local clip={Class="GuiObject",Name="ClipsDescendants"}
 local selected={object({})}
 visibility.Clear()
 visibility.Bind({clip},{GuiObject=selected,CanvasGroup=selected})
 assert(visibility.Hidden[clip])
 visibility.Clear()
 visibility.Bind({clip},{GuiObject={selected[1],object({})},CanvasGroup=selected})
 assert(not visibility.Hidden[clip])
 print("PASS: extracted content fallbacks, viewport skies, text strokes, surfaces and mixed inherited rows")
 local defaultAccess={Class="Instance",Name="Capabilities"}
 visibility.Clear()
 visibility.Bind({defaultAccess},{Instance=selected,Part=selected})
 assert(visibility.Hidden[defaultAccess])
 visibility.Clear()
 visibility.Bind({defaultAccess},{Instance=selected,Folder=selected})
 assert(not visibility.Hidden[defaultAccess])
 local unknown=setmetatable({},{__index=function() error("denied") end})
 visible=bind("Sound",{unknown},{"PlaybackRegion"})
 assert(visible(1),"missing controlling values keep editable rows available")
 local before=changes
 visibility.Clear()
 audio:set("AcousticSimulationEnabled",false)
 h:set("UseJumpPower",true)
 flushTasks()
 assert(changes==before and not next(visibility.Hidden))
 print("PASS: dynamic jump, image, constraint, service, unreadable data and stale listener handling")
end
local list=Explorer.Selection.List
for _, class in {"Part","Part","MeshPart","Folder","Part","Missing","MeshPart","Folder"} do
 local i=#list+1
 list[i]={Obj={ClassName=class, Setting=class=="MeshPart" and 2 or 1,
  Attributes={Level=i==1 and 1 or "other"}, Tags={i%2==0 and "Even" or "Odd"}}}
end
Properties.ShowExplorerProps()
for class, objects in Properties.ClassLists do
 local matched=0
 for _, node in list do
  local api=API.Classes[node.Obj.ClassName]
  while api do
   if api.Name==class then matched+=1 assert(objects[matched]==node.Obj) break end
   api=api.Superclass
  end
 end
 assert(matched==#objects)
end
do
 local original, oldView=Properties.ClassLists.Part,viewList[1]
 local row={Class="Part",Name="Setting",ValueType={Name="number"}}
 local objects=table.create(700)
 for n=1,700 do objects[n]={Setting=0} end
 viewList[1]=row
 Properties.ClassLists.Part=objects
 for _,n in {51,700} do
  objects[n].Setting=1
  Properties.ComputeConflicts(row)
  assert(not autoUpdateObjs["Part.Setting"],"unexamined rows are indeterminate")
  Properties.CheckVisibleConflicts(1,1)
  flushTasks()
  assert(not autoUpdateObjs["Part.Setting"] and not next(Properties.PendingConflicts),"late conflict found")
  objects[n].Setting=0
 end
 Properties.ComputeConflicts(row)
 Properties.CheckVisibleConflicts(1,1)
 flushTasks()
 assert(autoUpdateObjs["Part.Setting"]==objects[1],"uniform value restored after full comparison")
 Properties.ComputeConflicts(row)
 Properties.CheckVisibleConflicts(1,1)
 viewList[1]=oldView
 Properties.ClassLists.Part=original
 Properties.ShowExplorerProps()
 flushTasks()
end
assert(autoUpdateObjs["Part.Setting"]==list[1].Obj and not autoUpdateObjs["BasePart.Setting"])
do
 local prop={Class="Part",Name="Position",ValueType={Name="Vector3"}}
 local first={Position=Vector3.new(1,2,3)}
 local other={Position=first.Position}
 local denied=setmetatable({}, {__index=function() error("unavailable read") end})
 local key="Part.Position"
 local old=Properties.ClassLists.Part
 Properties.ClassLists.Part={denied, first, denied, other}
 Properties.ConflictSubProps.Vector3={"X","Y","Z"}
 Properties.ComputeConflicts(prop)
 assert(autoUpdateObjs[key]==first and autoUpdateObjs[key..".X"]==first,"an unavailable read cannot abort the properties refresh")
 other.Position=Vector3.new(9,2,3)
 Properties.ComputeConflicts({Class="Part",Name="Position",SubName=".X",RootType=prop.ValueType,ValueType={Name="float"}})
 assert(not autoUpdateObjs[key] and not autoUpdateObjs[key..".X"],"component edits clear stale uniform values when the root now differs")
 assert(autoUpdateObjs[key..".Y"]==first and autoUpdateObjs[key..".Z"]==first,"unaffected matching components still have readable values")
 Properties.ClassLists.Part=old
 Properties.ConflictSubProps.Vector3=nil
end
local seen={}
for _, prop in props do
 if prop.IsAttribute then assert(prop.MultiType and prop.Tags.ReadOnly) end
 if prop.TagName then seen[prop.TagName]=true end
end
assert(seen.Odd and seen.Even and not Properties.ClassLists.Missing)
do
 local dialog={Selection=list}
 function dialog.close() Properties.AttributeDialog=nil end
 Properties.AttributeDialog=dialog
 Settings.Properties.ShowAttributes=false
 Properties.ShowExplorerProps()
 assert(Properties.AttributeDialog==dialog,"refreshing the same selection leaves the attribute form open")
 for _,prop in props do
  assert(prop.Category~="Attributes","hidden attributes should not claim the selection has no attributes")
 end
 Settings.Properties.ShowAttributes=true
 inputSelection=list
 Explorer.Selection.List=table.clone(list)
 Properties.ShowExplorerProps()
 assert(not Properties.AttributeDialog and not inputSelection,"selection changes discard the old form and completed input targets")
 Explorer.Selection.List=list
 print("PASS: attribute visibility and selection-bound editor cleanup")
end
do
 local saved=Settings.Properties.MaxAttributes
 Settings.Properties.MaxAttributes=50
 for i=1,70 do list[2].Obj.Attributes["Extra"..i]=i end
 Properties.ShowExplorerProps()
 local count=0
 for _,prop in props do
  if not prop.IsAttribute then continue end
  count+=1
  if prop.AttributeName=="Level" then assert(prop.MultiType and prop.Tags.ReadOnly) end
 end
 assert(count==71 and not autoUpdateObjs["Instance.ATTR_Level"])
 for i=1,70 do list[2].Obj.Attributes["Extra"..i]=nil end
 Settings.Properties.MaxAttributes=saved
end
local remove = Properties.RegisterPluginRow("a", "count", "Count", function(selection)
 assert(table.isfrozen(selection) and selection[1]==list[1].Obj)
 return tostring(#selection)
end)
assert(not pcall(Properties.RegisterPluginRow, "a", "count", "Duplicate", function() end))
Properties.RegisterPluginRow("b", "count", "Broken", function() error("plugin failed") end)
Properties.RegisterPluginRow("c", "count", "Pending", coroutine.yield)
Properties.ShowExplorerProps()
assert(props[#props].PluginText=="Count: 8")
table.remove(list)
Properties.ShowExplorerProps()
assert(props[#props].PluginText=="Count: 7")
remove()
remove()
Properties.ShowExplorerProps()
for _, prop in props do assert(not prop.PluginText) end
do
 local savedNew, savedCleanup, savedWait = Instance.new, Main.AddCleanup, task.wait
 local cleanup, immediate
 Main.AddCleanup=function(fn) cleanup=fn end
 task.wait=function() end
 local count=0
 local function event()
  local callbacks={}
  local function connect(_,fn,once)
   local c={Connected=true}
   function c:Disconnect() self.Connected=false end
   table.insert(callbacks,{c,fn,once})
   return c
  end
  return {Connect=connect,Once=function(e,fn)return connect(e,fn,true)end,
   fire=function() if immediate then for _,v in callbacks do
    if v[1].Connected then if v[3] then v[1]:Disconnect() end v[2]() end
   end end end}
 end
 Instance.new=function()
  local e=event()
  return {AttributeChanged=e,SetAttribute=e.fire,Destroy=function()end}
 end
 immediate=true
 local parent={IsDescendantOf=function()return true end}
 local selection, members, nodes={}, {}, {}
 local tagOwners={}
 for i=1,600 do
  local obj={Attributes={},Tags={},ClassName="Part",Parent=parent,AttributeChanged=event(),
   GetAttributes=function(self)return self.Attributes end,
   HasTag=function(self,t)return table.find(self.Tags,t)~=nil end}
  local n={Class="Part",Obj=obj}
  members[n],nodes[obj],selection[i]=true,n,n
 end
 Explorer.Selection={List=selection,Map=members}
 Explorer.GetNodes=function()return nodes end
 service.CollectionService.GetAllTags=function()return {"Nearby"} end
 service.CollectionService.GetTagged=function()return tagOwners end
 local obj=selection[400].Obj
 obj.Tags={"Nearby"} tagOwners[1]=obj
 game.GetAttributes=function(o)count+=1 return o.Attributes end
 Properties.ShowExplorerProps() flushTasks()
 count=0
 Properties.ShowExplorerProps()
 assert(count==0,"held selection re-read cached empty attributes")
 obj.Attributes.Level=3 obj.AttributeChanged.fire()
 local detached=selection[599].Obj detached.Parent=nil detached.Tags={"Detached"}
 Properties.ShowExplorerProps()
 local names={}
 for _,p in props do names[p.TagName or p.Name]=true end
 assert(names.ATTR_Level and names.Detached and names.Nearby)
 immediate=false
 local other=selection[35].Obj other.Attributes.Late=true
 Properties.ShowExplorerProps()
 local found=false for _,p in props do if p.Name=="ATTR_Late" then found=true end end
 assert(found,"a deferred attribute signal hid a same-turn edit")
 cleanup() flushTasks()
 Instance.new,Main.AddCleanup,task.wait=savedNew,savedCleanup,savedWait
 local visible=false
 window={IsContentVisible=function() return visible end,SetTitle=function() end}
 local oldReads=count
 local updates=0
 Properties.Update=function() updates+=1 end
 local oldGetTags=service.CollectionService.GetTags
 local tags=0
 service.CollectionService.GetTags=function(self,item) tags+=1 return oldGetTags(self,item) end
 for i=1,100 do
  Properties.ShowExplorerProps()
 end
 assert(count==oldReads and tags==0 and updates==0,"hidden Properties must skip attribute, tag and conflict scans")
 assert(not next(autoUpdateObjs) and not next(Properties.ClassLists),"hidden selections release old instance references")
 local newest={ClassName="Part",Name="Newest",Attributes={Ready=true},Tags={"Fresh"}}
 Explorer.Selection={List={{Obj=newest}}}
 Properties.ShowExplorerProps()
 assert(updates==0)
""" + props[props.index('\t\tlocal function resumeProperties'):props.index('\n\t\twindow.OnActivate:Connect(resumeProperties)')] + r"""
 visible=true
 resumeProperties()
 assert(updates==1 and Properties.ClassLists.Part[1]==newest and autoUpdateObjs["Instance.ATTR_Ready"]==newest)
 local function hasRow(name)
  for _,row in props do if row.Name==name then return true end end
  return false
 end
 assert(hasRow("ATTR_Ready") and hasRow("Fresh"),"restoring builds the latest selection")
 visible=false
 newest.Tags={"Current"}
 newest.Attributes={Replaced=3}
 resumeProperties()
 assert(updates==1)
 visible=true
 resumeProperties()
 assert(updates==2 and hasRow("ATTR_Replaced") and hasRow("Current") and not hasRow("Fresh") and not hasRow("ATTR_Ready"),
   "restoring the same selection rereads tag and attribute membership")
 print("PASS: hidden Properties skips 100 selections and reopens with current tags and attributes")
end
end
"""
program += "\ndo\nlocal Properties = {}\nlocal Colors = {Grid=Color3.fromRGB(32,34,39), Surface=Color3.fromRGB(25,26,31)}\n"
program += props[props.index('\t\tProperties.EntryTemplate = create({'):props.index('\t\tlocal add = Properties.EntryTemplate')]
program += props[props.index('\t\tlocal enumArrow = Properties.EntryTemplate'):props.index('\t\tlocal rightButton = Properties.EntryTemplate')]
program += """
local entry = Properties.EntryTemplate
local arrow = entry.ValueFrame.EnumArrow
assert(not arrow.Visible and arrow.Native.Image==Lib.PanelAsset("dropdown") and arrow.Native.Size==UDim2.fromOffset(12,12))
local controls = entry.ValueFrame.SoundPreview
assert(controls.ControlButton.Size == UDim2.fromOffset(16,16))
assert(controls.ControlButton.Icon.Position == UDim2.fromOffset(0,0))
local track=controls.TimeLine
assert(controls.ControlButton.Position==UDim2.fromOffset(1,2))
assert(controls.UISizeConstraint.MaxSize.X == 101 and track.Position == UDim2.fromOffset(17,2))
assert(track.Size == UDim2.new(1,-17,0,17) and track.ClipsDescendants)
assert(track.Groove.Position == UDim2.fromOffset(0,8) and track.Groove.Size == UDim2.new(1,0,0,3))
assert(track.Travel.Size == UDim2.new(1,-11,0,13) and track.Travel.Position == UDim2.fromOffset(1,2))
assert(track.Travel.Slider.Size == UDim2.fromOffset(9,13) and track.Travel.Slider.Position == UDim2.fromOffset(0,0))
assert(track.Travel.Slider.BorderSizePixel == 1 and track.Travel.ZIndex == 2)
assert(track.BackgroundColor3.R==40/255 and track.Groove.BackgroundColor3.R==73/255)
local rowLine, columnLine = entry.RowDivider, entry.ValueFrame.Line
assert(rowLine.BackgroundColor3 == Colors.Grid and columnLine.BackgroundColor3 == Colors.Grid)
assert(rowLine.Size.Y.Offset == 1 and rowLine.Position.Y.Scale == 1 and rowLine.Position.Y.Offset == -1)
assert(columnLine.Size.X.Offset == 1 and columnLine.Position.X.Offset == 0 and columnLine.Size.Y.Scale == 1)
do
 local inputBox, inputTextBox
 local Lib={StudioText=Lib.StudioText,ViewportTextBox={convert=function() end}}
 Properties.Window={GuiElems={Content={List=propsFrame}}}
""" + props[props.index('\tProperties.InitInputBox = function()'):props.index('\n\tProperties.SetInputProp = function')] + """
 Properties.InitInputBox()
 assert(inputBox.BorderMode==Enum.BorderMode.Inset and inputBox.BorderSizePixel==1 and inputBox.BorderColor3==Settings.Theme.Focus,
  "the focus border fits inside the edited cell at the clipped list edge")
 assert(inputBox.ZIndex>rowLine.ZIndex and inputBox.ZIndex>columnLine.ZIndex and inputTextBox.ZIndex>=inputBox.ZIndex,
  "the editor stays above both grid lines")
end
local module=(function()
""" + (ROOT/'src/Apps/Properties/Components/PropertyRow.lua').read_text(encoding='utf-8') + """
end)()
local tooltips={}
Lib.StudioTooltip=function(gui,callback) tooltips[gui]=callback end
Lib.Checkbox={new=function() return {Gui=Instance.new("Frame"), OnInput=signal()} end}
Main.MiscIcons.GetLabel=function() return Instance.new("ImageLabel") end
createSimple("TextButton",{Name="TagRemove",Parent=entry})
local attached=false
Properties.FullNameFrame={TextLabel={},Visible=false}
Properties.FullNameFrameAttach={SetData=function() end,Enable=function() attached=true end,Disable=function() attached=false end}
local dropdown = (function()
""" + (ROOT/'src/Apps/Properties/Components/PropertyDropdown.lua').read_text(encoding='utf-8') + """
end)().Main()
module.InitDeps({Main=Main,Lib=Lib,Apps={PropertyDropdown=dropdown},service=service})
local items={{CategoryName="Appearance"}}
Properties.Index=0
local boxes = {}
local selected
local row=module.Main().Create(Properties,{ViewList=items,Expanded={},Checkboxes=boxes,GetFrame=function() return propsFrame end,GetInputProp=function() return selected end})(1)
local edits = 0
Properties.SetProp = function(prop, value)
	edits += 1
	assert(prop == items[1] and (value == false or value == nil))
end
boxes[1].Toggled = false
boxes[1].OnInput:Fire()
items[1] = {ValueType={Name="bool"},Tags={ReadOnly=true}}
row.BaseColor=Color3.new(0,0,0)
row.Gui.MouseEnter:Fire()
assert(row.Gui.ReadOnlyHover.Visible and row.Gui.BackgroundColor3 == row.BaseColor)
items[1].Tags.ReadOnly=false
row.PaintHover()
assert(not row.Gui.ReadOnlyHover.Visible and row.Gui.BackgroundColor3 ~= row.BaseColor)
row.Gui.MouseLeave:Fire()
items[1].Tags.ReadOnly=true
boxes[1].OnInput:Fire()
items[1] = {ValueType={Name="string"},Tags={}}
boxes[1].OnInput:Fire()
assert(edits == 0, "a recycled checkbox cannot edit a category, read-only value or text")
items[1] = {ValueType={Name="bool"},Tags={}}
boxes[1].OnInput:Fire()
items[1] = {ValueType={Name="PhysicalProperties"},Tags={}}
boxes[1].OnInput:Fire()
assert(edits == 2, "editable checkbox types still submit values")
items[1] = {CategoryName="Appearance"}
local label=row.GuiElems.PropName
local mouse={UserInputType=Enum.UserInputType.MouseMovement}
label.Text="Appearance"
label.TextFits=false
label.InputBegan:Fire(mouse)
assert(attached and Properties.FullNameFrame.TextLabel.Text=="Appearance","a clipped category displays its own title")
label.InputEnded:Fire(mouse)
assert(not attached and not Properties.FullNameFrame.Visible)
items[1]={Class="Instance",Name="ATTR_Name",DisplayName="Name",IsAttribute=true}
label.Text="Name"
label.InputBegan:Fire(mouse)
assert(attached and Properties.FullNameFrame.TextLabel.Text=="Name" and not tooltips[row.GuiElems.NameFrame]())
print("PASS: clipped category and attribute labels on a recycled Properties row")
items[1]={Class="TextLabel",Name="TextYAlignment",ValueType={Category="Enum",Name="TextYAlignment"},Tags={}}
row.BoundProperty=items[1]
local presses=0
Properties.SetInputProp=function(prop,index)
 assert(index==1 and prop==items[1])
 selected=prop
 presses+=1
end
row.GuiElems.ValueBox.MouseButton1Down:Fire()
assert(presses==1 and selected==items[1],"a value click selects the dropdown without an event on the parent frame")
selected=nil
label.InputBegan:Fire({UserInputType=Enum.UserInputType.Touch})
assert(presses==2 and selected==items[1])
row.GuiElems.ValueBox.MouseButton1Down:Fire()
assert(presses==3)
local cell, button=row.GuiElems.ValueFrame,row.GuiElems.ValueBox
row.Editing=true
row.GuiElems.EnumArrow.Visible=true
row.PaintHover()
local outline=cell:FindFirstChildOfClass("UIStroke")
assert(outline.Enabled and outline.Color.R==40/255 and cell.BackgroundColor3.R==25/255)
row.Gui.MouseEnter:Fire()
assert(cell.BackgroundColor3.R==25/255,"hovering the property name leaves the selected field dark")
button.MouseEnter:Fire()
local hover=cell.BackgroundColor3
assert(hover.R==32/255 and hover.G==34/255 and hover.B==39/255)
button.MouseLeave:Fire()
assert(cell.BackgroundColor3.R==25/255)
button.MouseEnter:Fire()
row.Editing=false
row.GuiElems.EnumArrow.Visible=false
row.PaintHover()
assert(not outline.Enabled and cell.BackgroundColor3.R==40/255,"leaving selection restores the normal row hover")
print("PASS: selected property hover is confined to the dropdown value and resets on deselection")
print("PASS: filled Studio dropdown arrow, direct value clicks and property name touch selection")
end
"""
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'check.luau';p.write_text(program,encoding='utf-8')
 try:subprocess.run([str(ROOT/'.tools/bin/luau.exe'),str(p)],check=True)
 except subprocess.CalledProcessError:
  (ROOT/'.build/properties-view-failure.luau').write_text(program,encoding='utf-8')
  raise
