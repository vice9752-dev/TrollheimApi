"""Run the native menu adapter and optional Minimap integration in independent Lua 5.4 VMs."""
import argparse
from pathlib import Path
import shutil

from lupa.lua54 import LuaRuntime
from lua_fixture import mod_workspace

ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "Binaries/Win64/ue4ss/Mods"


def verify(minimap):
    minimap = minimap.resolve() if minimap else None
    with mod_workspace() as mods:
        shutil.copytree(RUNTIME, mods)
        shared = {}

        def vm():
            lua = LuaRuntime(unpack_returned_tuples=True)
            g = lua.globals()
            g.put, g.get = shared.__setitem__, shared.get
            g.libs = (mods / "shared").as_posix()
            lua.execute("""
                package.path = libs.."/?.lua;"..libs.."/?/?.lua;"..package.path
                ModRef = {SetSharedVariable=function(_,k,v) put(k,v) end,
                          GetSharedVariable=function(_,k) return get(k) end}
                function RegisterConsoleCommandHandler() end
                settings = require("TrollheimAPI.settings")
            """)
            return lua

        ui, owner = vm(), vm()
        shutil.copyfile(ROOT / "tools/menu_fixture.lua", "menu_fixture.lua")
        ui.eval("dofile")("menu_fixture.lua")
        ui.execute("""
            nativeCalls, nativeStops = 0, 0
            package.loaded["TrollheimAPI.native"] = {access=function() end, register=function(id,g)
                nativeCalls=nativeCalls+1
                return function() nativeStops=nativeStops+1 end
            end}
            TrollheimNativePages = {Early=2}
        """)
        ui.eval("dofile")((mods / "TrollheimModSettings/Scripts/main.lua").as_posix())
        ui.execute("""
            assert(nativeCalls==1 and TrollheimNativePages==nil)
            local register=TrollheimRegisterSettingsV1
            register("Early",2); register("Late",3); register("late",3)
            assert(nativeCalls==2)
            assert(timerDelay==32); tick(); assert(not tick and scans==1)
            openScreen(false); created(screen); assert(timerDelay==32 and scans==1)
            tick(); assert(tabs.button and timerDelay==32 and scans==2)
        """)
        if minimap:
            directory = mods / "TrollheimMinimap"
            directory.mkdir()
            prefs = directory / "Scripts/preferences.lua"
            prefs.parent.mkdir()
            shutil.copyfile(minimap, prefs)
            config = directory / "settings.ini"
            config.write_text("size=90\nzoom=2\nx=85\ny=10\n")
            owner.globals().prefs = owner.eval("dofile")(prefs.as_posix())
            owner.globals().config = config.as_posix()
            owner.execute("""
                assert(not prefs.connect(nil) and not prefs.connect({settings={}}))
                handle = prefs.connect({settings=settings})
                original = prefs.load(config)
                assert(handle:get("size")==90 and handle:get("x")==85)
            """)
            ui.execute("""
                tick()
                assert(tabs.page:GetVisibility()==1 and vanilla:GetVisibility()==4)
                tabs.selected="Mods"; tick()
                local rows=tabs.page.WidgetTree.RootWidget.children
                assert(#rows==#settings.describe("TrollheimMinimap")+2 and rows[2].Text_SettingName.text=="Trollheim Minimap (TrollheimMinimap)")
                assert(rows[3].Text_SettingName.text=="Map size" and rows[3].Text_SettingValue.text=="90%")
                assert(rows[1].Text_SettingName.text=="Performance diagnostics")
                pressController("Down"); tick(); pressController(nil); tick()
                assert(vanilla:GetVisibility()==1 and pc.focus==rows[3].Slider_SettingValue)
                pc.focus.change(.75)
                pc.focus=assert(pc.focus.nav[3])
                pc.focus.change(pc.focus.position + pc.focus.step)
                assert(pc.focus.nav[2]==rows[3].Slider_SettingValue)
                local colors=rows[7]
                assert(colors.Text_SettingName.text=="Day and night colors" and colors.CheckBox_Button.style==colors.CheckedStyle)
                colors.CheckBox_Button:click(); tick()
                assert(colors.CheckBox_Button.style==colors.UncheckedStyle)
                tabs.selected="Video"; tick()
                assert(vanilla:GetVisibility()==4 and tabs.page:GetVisibility()==1)
            """)
            owner.execute("""
                assert(handle:get("size")==125 and handle:get("zoom")==3)
                local draft=prefs.load(config)
                draft.size=original.size
                draft.zoom=original.zoom
                draft.y=25
                assert(prefs.apply(handle,config,draft,original))
                prefs.sync(handle,draft)
                assert(draft.size==125 and draft.zoom==3 and draft.y==25)
                local disk=prefs.load(config)
                assert(disk.size==125 and disk.zoom==3 and disk.y==25 and disk.x==85 and disk.dynamicColors==false)
            """)
            ui.execute("""
                tabs.selected="Mods"; tick()
                assert(tabs.page.WidgetTree.RootWidget.children[6].Text_SettingValue.text=="25%")
                screen.dead=true; tick(); assert(not timerDelay)
            """)
            separate = vm()
            separate.globals().prefs = separate.eval("dofile")(prefs.as_posix())
            separate.execute('assert(prefs.connect({settings=settings}):get("size")==125)')
        else:
            ui.execute("screen.dead=true; tick()")

        (mods / "Demo").mkdir()
        owner.execute("""
            demo=settings.register("Demo",{
                mode={kind="choice", options={"near","far"},labels={far="Café | 50% = 2"},default="near",order=1},
                show={kind="boolean",default=true,order=2},
                depth={kind="integer",min=0,max=10,step=3,default=1,order=3},
                scale={kind="float",min=-0.5,max=1.1,step=.25,default=.2,order=4},
                positive={kind="integer",min=9007199254740992,max=9007199254740993,default=9007199254740992,order=5},
                negative={kind="integer",min=-9007199254740993,max=-9007199254740992,default=-9007199254740993,order=6},
                low={kind="integer",min=math.mininteger,max=math.mininteger+3,default=math.mininteger,order=7},
                high={kind="integer",min=math.maxinteger-3,max=math.maxinteger,default=math.maxinteger,order=8},
                wide={kind="integer",min=math.mininteger,max=math.maxinteger,default=0,order=9},
                coarse={kind="integer",min=math.mininteger,max=math.maxinteger,step=math.maxinteger,default=0,order=10},
                pairs={kind="integer",min=math.mininteger,max=math.maxinteger,step=2,default=0,order=11},
                big={kind="integer",min=0,max=9007199254740993,step=1,default=0,order=12}
            })
        """)
        ui.execute("""
            openScreen(true); tick(); tabs.selected="Mods"; tick()
            local rows=tabs.page.WidgetTree.RootWidget.children
            assert(tabs.switcher.children[1]==tabs.page and rows[2].Text_SettingName.text=="Demo (Demo)")
            function tap(key)
                pressController(key); tick()
                pressController(nil); tick()
            end
            local mode, show, depth, scale = rows[3], rows[4], rows[5], rows[6]
            assert(mode.Rotator_SettingValue.value=="near" and show.CheckBox_Button.style==show.CheckedStyle)
            mode.Button_Increase:click(); tick()
            assert(mode.Rotator_SettingValue.value=="Café | 50% = 2" and settings.read("Demo","mode")=="far")
            tap("Left"); assert(mode.Rotator_SettingValue.value=="near")
            tap("Right"); assert(mode.Rotator_SettingValue.value=="Café | 50% = 2")
            mode.Button_Decrease:click(); mode.Button_Increase:click(); tick()
            show.CheckBox_Button:click(); tick()
            assert(show.CheckBox_Button.style==show.UncheckedStyle)
            tap("Confirm")
            assert(show.CheckBox_Button.style==show.CheckedStyle)
            tap("Left")
            assert(settings.read("Demo","show")==false)
            depth.Slider_SettingValue.change(1); tick()
            tap("Down"); tap("Right")
            assert(settings.read("Demo","scale")==.25)
            scale.Slider_SettingValue.change(1); tick()
            assert(scale.Text_SettingValue.text=="1.1")
            tap("Left"); assert(settings.read("Demo","scale")==1)
            scale.Slider_SettingValue.change(0); tick()
            assert(settings.read("Demo","scale")==-.5)
            local function expect(row, key, expected)
                local actual = settings.read("Demo", key)
                assert(math.type(actual) == "integer" and actual == expected)
                assert(row.Text_SettingValue.text == tostring(expected))
            end
            local function slide(row, at)
                assert(not row.Slider_SettingValue.locked)
                row.Slider_SettingValue.change(at); tick()
            end
            for _, case in ipairs({
                {rows[7], "positive", 9007199254740992, 9007199254740993},
                {rows[8], "negative", -9007199254740993, -9007199254740992},
                {rows[9], "low", math.mininteger, math.mininteger + 3},
                {rows[10], "high", math.maxinteger - 3, math.maxinteger}
            }) do
                local row, key, lo, hi = table.unpack(case)
                slide(row, 0); tap("Right"); expect(row, key, lo + 1)
                tap("Left"); expect(row, key, lo)
                slide(row, 1); tap("Left"); expect(row, key, hi - 1)
                tap("Right"); expect(row, key, hi)
            end
            local wide, coarse, pairsRow = rows[11], rows[12], rows[13]
            slide(wide, .75); expect(wide, "wide", 0x4000000000000000)
            tap("Right"); expect(wide, "wide", 0x4000000000000001)
            slide(wide, 1); tap("Right"); expect(wide, "wide", math.maxinteger)
            tap("Left"); expect(wide, "wide", math.maxinteger - 1)
            slide(wide, 0); tap("Left"); expect(wide, "wide", math.mininteger)
            slide(coarse, 1); tap("Left"); expect(coarse, "coarse", math.maxinteger - 1)
            tap("Left"); expect(coarse, "coarse", -1)
            tap("Left"); expect(coarse, "coarse", math.mininteger)
            slide(pairsRow, .5); expect(pairsRow, "pairs", 0)
            slide(pairsRow, 1); tap("Left"); expect(pairsRow, "pairs", math.maxinteger - 1)
            tap("Right"); expect(pairsRow, "pairs", math.maxinteger)
            slide(rows[14], 1); expect(rows[14], "big", 9007199254740993)
            pressController("Open"); tick()
            pressController(nil); tick()
            assert(tabs.selected=="Video")
        """)
        owner.execute('assert(demo:get("mode")=="far" and demo:get("show")==false and demo:get("depth")==10)')
        refreshed = vm()
        refreshed.execute('demo=settings.register("Demo",{mode={kind="choice",options={"far","near"},labels={near="Close range"},default="near",order=1},show={kind="boolean",default=false,order=2}})')
        ui.execute("""
            tabs.selected="Mods"; tick()
            local mode=tabs.page.WidgetTree.RootWidget.children[3]
            assert(mode.Rotator_SettingValue.value=="far")
            mode.Button_Increase:click(); tick()
            assert(mode.Rotator_SettingValue.value=="Close range" and settings.read("Demo","mode")=="near")
        """)
        ui.execute('''
            tabs.selected="Mods"; tick()
            local rows=tabs.page.WidgetTree.RootWidget.children
            staleButton=rows[4].CheckBox_Button
            staleButton:click()
        ''')
        reloaded = vm()
        reloaded.execute('replacement=settings.register("Demo",{color={kind="choice",options={"red","blue"},default="blue"},show={kind="boolean",default=false}},{label="Reloaded"})')
        ui.execute("""
            staleButton:click(); tick()
            local rows=tabs.page.WidgetTree.RootWidget.children
            assert(rows[2].Text_SettingName.text=="Reloaded (Demo)" and rows[3].Rotator_SettingValue.value=="blue")
            assert(settings.read("Demo","mode")==nil and pc.focus==rows[4].CheckBox_Button)
            assert(settings.read("Demo","show")==false)
        """)
        ui.execute("""
            local visiblePage, fastTick = tabs.page, tick
            local before = scans
            screen.on=false; tick()
            assert(timerDelay==250)
            for i=1,10 do tick() end
            local slowTick=tick
            assert(scans==before and tabs.page==visiblePage)
            screen.on=true; slowTick()
            assert(timerDelay==32 and tabs.page==visiblePage and scans==before)
            slowTick(); fastTick(); assert(timerDelay==32 and scans==before)

            local staleScreen, staleTabs = screen, tabs
            local button = visiblePage.WidgetTree.RootWidget.children[4].CheckBox_Button
            button:click()
            function button:SetStyle() error("redrew a destroyed menu") end
            function staleScreen:IsActivated() error("queried a recycled settings screen") end
            function staleTabs:RemoveTab() error("removed a destroyed tab") end
            openScreen(true, staleScreen:GetAddress())
            button:click()
            tick()
            assert(timerDelay==32 and tabs.page~=visiblePage and settings.read("Demo","show")==true)
            button:click(); tick(); assert(settings.read("Demo","show")==true)
            local previous = tabs.page
            previous:RemoveFromParent()
            previous.dead = true
            function previous:RemoveFromParent() error("touched a collected Mods page") end
            tick()
            assert(tabs.button and tabs.page~=previous and #tabs.switcher.children==1)
            tabs.selected="Mods"; tick()
        """)
        owner.execute('demo:unregister()')
        reloaded.execute('assert(replacement:isRegistered()); replacement:unregister()')
        ui.execute('tick()')
        if minimap:
            ui.execute('assert(tabs.button and tabs.page.WidgetTree.RootWidget.children[2].Text_SettingName.text=="Trollheim Minimap (TrollheimMinimap)")')
        else:
            ui.execute('assert(tabs.button and tabs.page.WidgetTree.RootWidget.children[1].Text_SettingName.text=="Performance diagnostics")')
        ui.execute("""
            tabs.selected="Mods"; tick()
            local function rows() return tabs.page.WidgetTree.RootWidget.children end
            rows()[1].Button_Increase:click()
            assert(rows()[1].Text_SettingName.text=="Mod settings")
            rows()[2].Button_Increase:click()
            assert(rows()[2].Text_SettingName.text=="Stop capture")
            local originalLoad=package.loadlib
            local micros=100000
            package.loadlib=function(path,symbol)
                if symbol=="DiagnosticMicroseconds" then return function() return micros end end
                return originalLoad(path,symbol)
            end
            local produce=assert(load('local d=require("TrollheimAPI.diagnostics"); return d',
                "@/Mods/Fixture/Scripts/main.lua"))
            package.loaded["TrollheimAPI.diagnostics"]=nil
            ExecuteInGameThreadWithDelay=function() return 1 end
            local d=produce()
            d.call("PackReport","observe","sample",function() end)
            d.call("PartyAlerts","watchWorld","sample",function()
                micros=micros+15000
            end)
            assert(not select(3,require("TrollheimAPI.diagnostics_report").snapshot()))
            local originalSet=ModRef.SetSharedVariable
            ModRef.SetSharedVariable=function(self,k,v)
                if k:find("/metric/",1,true) then error("test counter write failure") end
                return originalSet(self,k,v)
            end
            d.count("reflection","hits","PartyAlerts")
            ModRef.SetSharedVariable=originalSet
            package.loadlib=originalLoad
            rows()[2].Button_Increase:click()
            assert(rows()[6].Text_SettingName.text==require("TrollheimAPI.diagnostics_report").incompleteWarning)
            assert(rows()[3].Text_SettingName.text:find("1/2  PartyAlerts",1,true))
            rows()[3].Button_Increase:click()
            assert(rows()[3].Text_SettingName.text:find("2/2  PackReport",1,true))
            rows()[4].Button_Increase:click()
            assert(rows()[4].Text_SettingName.text=="observe")
            rows()[5].Button_Increase:click()
            assert(rows()[5].Text_SettingName.text:find("Saved in TrollheimModSettings",1,true))
            tap("Back")
            assert(rows()[1].Text_SettingName.text=="Performance diagnostics")
            local last=tick
            local multiplayer=require("TrollheimAPI.multiplayer")
            local plain=#rows()
            multiplayer._publish({{kind="missing",id="Trail",label="Trail Markers",host="2"}})
            screen.on=false; tick(); screen.on=true; tick(); tabs.selected="Video"; tick(); tabs.selected="Mods"; tick()
            assert(#rows()==plain+4 and rows()[2].Text_SettingName.text=="Missing: Trail Markers 2")
            assert(rows()[3].Rotator_SettingValue.value=="Stay" and rows()[4].Rotator_SettingValue.value=="Leave")
            assert(pc.focus==rows()[3].Button_Increase)
            local leaves=0
            multiplayer.leave=function() leaves=leaves+1; return true end
            rows()[4].Button_Increase:click(); assert(leaves==0)
            assert(rows()[4].Text_SettingName.text:find("confirm",1,true))
            rows()[4].Button_Increase:click(); assert(leaves==1)
            rows()[3].Button_Increase:click()
            assert(#rows()==plain and rows()[1].Text_SettingName.text=="Performance diagnostics")
            assert(select(2,multiplayer.issues())==true)
            last=tick
            ModRef.OnUnload(); assert(not timerDelay and not tabs.button and #tabs.switcher.children==0)
            assert(nativeStops==2 and TrollheimRegisterSettingsV1==nil)
            local count=scans
            created(screen); last(); assert(not timerDelay and scans==count)
        """)
    print("Native tab adapter, input callback, focus navigation, persistence and teardown passed.")
    if minimap:
        print("Minimap legacy INI, native sliders and checkbox, F6 merge and fresh mod state passed.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--minimap", type=Path, help="Path to TrollheimMinimap/Scripts/preferences.lua")
    verify(parser.parse_args().minimap)
