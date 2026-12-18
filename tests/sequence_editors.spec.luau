do
 local uis=service.UserInputService
 picker:Show()
 local surface=content.ColorSpaceFrame.ColorSpace
 picker:SetColor(Color3.new(1,1,1))
 local touch={UserInputType=Enum.UserInputType.Touch, Position=Vector2.new(surface.AbsolutePosition.X+219,surface.AbsolutePosition.Y)}
 surface.InputBegan:Fire(touch)
 assert(picker.Color:ToHex()=="FF0000")
 touch.Position=Vector2.new(surface.AbsolutePosition.X+146,surface.AbsolutePosition.Y)
 uis.InputChanged:Fire(touch)
 assert(picker.Color:ToHex()=="00FF00")
 uis.WindowFocusReleased:Fire()
 touch.Position=surface.AbsolutePosition
 uis.InputChanged:Fire(touch)
 assert(picker.Color:ToHex()=="00FF00")
 picker.Window:Close(true)
 print("PASS: color touch drag and focus loss")
end
do
 local ColorSequence={new=function(v) return {Keypoints=v} end}
 local ColorSequenceKeypoint={new=function(t,c) return {Time=t,Value=c} end}
 local NumberSequence=ColorSequence
 local NumberSequenceKeypoint={new=function(t,v,e) return {Time=t,Value=v,Envelope=e} end}
 local savedFocus = methods.IsFocused
 function methods:IsFocused() return false end
SEQUENCE_EDITORS_SOURCE()

 for _,editor in {Lib.NumberSequenceEditor,Lib.ColorSequenceEditor} do
  local w=editor.new()
  local colors=editor==Lib.ColorSequenceEditor
  local original={Keypoints={{Time=0,Value=colors and Color3.new(1,0,0) or 1,Envelope=0},{Time=1,Value=colors and Color3.new(0,1,0) or 3,Envelope=0}}}
  local count,last=0
  w.OnSelect:Connect(function(v) count+=1 last=v end)
  w:SetSequence(original)
  assert(count==0)
  w.Window.Gui.Main.Content.Reset.MouseButton1Click:Fire()
  assert(count==1 and last==original)
 end
 methods.IsFocused = savedFocus
 print("PASS: sequence init and reset")
end
