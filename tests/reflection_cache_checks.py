from pathlib import Path
import subprocess,tempfile
ROOT=Path(__file__).resolve().parents[1]
s=(ROOT/'main.lua').read_text();a=s.index('\tlocal function DecodeRMD(');b=s.index('\n\tMain.ShowGui',a)
source=s[a:b]
version=s[s.index('\tMain.LocalDepsUpToDate = function('):s.index('\n\tMain.Init = function(')]
save=s[s.index('\t\tif Main.Elevated and env.writefile and not Main.LocalDepsUpToDate() then'):s.index('\n\t\tintro.SetProgress("Initializing src/Shared/Lib.lua"')]
lib_source=(ROOT/'src/Shared/Lib.lua').read_text(encoding='utf-8')
parser=lib_source[lib_source.index('Lib.ParseXML ='):lib_source.index('Lib.FastWait =')]
fixture="""local shared={} local getgenv=function() return shared end
local Main={Elevated=true,RobloxVersion="v1",DepsVersionData={"v1"},LocalDepsUpToDate=function() return true end}
local raw="xml1" local parses=0
local game={HttpGet=function() return "downloaded-xml" end}
local Lib={ReadFile=function() return raw end}
function Lib.ParseXML()
 parses+=1
 local props={tag="Properties",children={{attrs={name="Name"},children={{text="Folder"}}}}}
 return {children={{children={{children={{children={props}}}},{children={}}}}}}
end
"""+source+"""
local a=Main.FetchRMD() local b=Main.FetchRMD()
assert(parses==1 and a.Classes.Folder and b.Classes.Folder)
a.Classes.Folder.Name="mutated" a.Classes.Folder.Properties.test={Name="bad"}
local c=Main.FetchRMD() assert(c.Classes.Folder.Name=="Folder" and not c.Classes.Folder.Properties.test,"cached snapshot stays isolated")
raw="xml2" Main.FetchRMD() assert(parses==2,"raw XML change invalidates cache")
Main.RobloxVersion="v2" Main.FetchRMD() assert(parses==3,"engine version change invalidates cache")
shared.DexReflectionMetadataCache.Schema=0 Main.FetchRMD() assert(parses==4,"parser schema change invalidates cache")
local progress={}
Main.FetchRMD(function(message) progress[#progress+1]=message end)
assert(table.concat(progress,"|")=="Reading dex-explorer/rbx_rmd.dat|Reading ReflectionMetadata.xml","cached reflection status names the file")
raw=nil progress={}
Main.FetchRMD(function(message) progress[#progress+1]=message end)
assert(table.concat(progress,"|")=="Reading dex-explorer/rbx_rmd.dat|Downloading ReflectionMetadata.xml|Reading ReflectionMetadata.xml","missing cache reports the actual download")
print("PASS: reflection cache isolation, exact XML, engine version and parser schema invalidation")
"""+parser+"""
local document = Lib.ParseXML([[
<?xml version="1.0"?>
<roblox>
    <!-- This comment must not create a text node. -->
    <Item class="Metadata"><string name="Name">  Text &amp; value  </string></Item>
    <Empty />
    Tail text
</roblox>
]])
local root = document.children[1]
assert(root.tag == "roblox" and #root.children == 3)
local first = root.children[1]
assert(first.tag == "Item" and first.attrs.class == "Metadata")
local field = first.children[1]
assert(field.tag == "string" and field.attrs.name == "Name")
assert(field.children[1].text == "Text &amp; value" and #field.children == 1)
assert(root.children[2].tag == "Empty" and #root.children[2].children == 0)
assert(root.children[3].text == "Tail text")
print("PASS: reflection XML tree, comments, escaping, attribute values and significant whitespace")
local xml = [[<roblox><Item class="ReflectionMetadataClasses"><Item class="ReflectionMetadataClass">
<Properties><string name="Name">Folder</string></Properties></Item></Item>
<Item class="ReflectionMetadataEnums"></Item></roblox>]]
local downloads = 0
game.HttpGet = function()
 downloads+=1
 return xml
end
for _, bad in {"", "<html>unavailable</html>", "<roblox><Item>", "<roblox><Item/><Item/></roblox>"} do
 raw = bad
 Main.DepsVersionData[1] = "v2"
 local before = downloads
 local ok, result = pcall(Main.FetchRMD)
 assert(ok and result.Classes.Folder and Main.RawRMD==xml, "corrupt reflection cache must recover")
 assert(downloads==before+1 and Main.DepsVersionData[1]=="", "repair invalidates the on-disk cache")
end
raw = xml
local previous = downloads
assert(Main.FetchRMD().Classes.Folder and downloads==previous)
raw=nil
game.HttpGet=function() return "<html>maintenance</html>" end
local ok,err=pcall(Main.FetchRMD)
assert(not ok and tostring(err):find("ReflectionMetadata.xml",1,true) and Main.RawRMD==xml, "reject invalid downloads before replacing good data")
print("PASS: corrupt reflection metadata repair and bad download rejection")
"""+version+r"""
Main.ClientVersion = "client"
for _,bad in {{"client"}, {"client",""}, {"client","bad"}, {"other","version-abc123"}} do
 Main.DepsVersionData = bad
 assert(not Main.LocalDepsUpToDate(), "incomplete or stale cache version")
end
Main.DepsVersionData = {"client", "version-abc123"}
assert(Main.LocalDepsUpToDate())
Main.DepsVersionData = nil
Main.RawAPI = "api"
local intro = {SetProgress=function() end}
local files, fail, warned = {},nil,0
local function warn() warned+=1 end
local env = {writefile=function(path,value)
 if path==fail then error("disk full") end
 files[path]=value
end}
local function writeCache()
"""+save+r"""
end
for _,path in {"dex-explorer/rbx_api.dat","dex-explorer/rbx_rmd.dat","dex-explorer/deps_version.dat"} do
 fail=path
 table.clear(files)
 assert(pcall(writeCache) and not files["dex-explorer/deps_version.dat"], "cache failure should not abort startup or mark a partial cache fresh")
end
assert(warned==3)
fail=nil
writeCache()
assert(files["dex-explorer/deps_version.dat"]=="client\nv2" and files["dex-explorer/rbx_api.dat"]=="api" and files["dex-explorer/rbx_rmd.dat"]==xml)
print("PASS: cache version validation and interrupted metadata writes")
"""
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'check.luau';p.write_text(fixture)
 subprocess.run([str(ROOT/'.tools/bin/luau.exe'),str(p)],check=True)
