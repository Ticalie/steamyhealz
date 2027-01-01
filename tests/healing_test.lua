-- Steamy Healz: the pure heal-size rules, and the addon run in a mock game.
T.test("heal sizes, limits and colour points agree", function()
  local R = T.load("SteamyHealz_Rules.lua").Rules
  assert(R.Amount("Heals a friendly target for 295 to 341.")==318)
  assert(R.Amount("Heal your target for 1,966 to 2,194.")==2080)
  assert(R.Amount("nothing")==nil)
  local s=R.Sizes{{id=1,amount=50},{id=2,amount=300},{id=3,amount=600},{id=4,amount=900}}
  assert(s.small.id==2 and s.medium.id==3 and s.big.id==4)
  local two=R.Sizes{{id=1,amount=50},{id=2,amount=90}}; assert(two.big.id==2 and two.medium.id==1 and not two.small)
  local one=R.Sizes{{id=1,amount=50}}; assert(one.big.id==1 and not one.medium and not one.small)
  assert(R.OverTime("Heals a friendly target for 93 to 107 and another 98 over 21 sec.")==98 and R.OverTime("Heals the target of 45 damage over 15 sec.")==45)
  assert(R.Pick(R.Limits(nil,1000,true),.1)==nil,"no direct heal, no colour")
  assert(R.Pick(R.Limits(one,100,true),.4)=="big" and R.Pick(R.Limits(two,100,true),.6)==nil)
  local n=0
  for _,max in ipairs{60,500,1500,3000,9000} do for _,early in ipairs{true,false} do
   local l=R.Limits(s,max,early); local p=R.Points(l)
   for i=2,#p do assert(p[i][1]>p[i-1][1]) end
   for i=0,1000 do local x=i/1000+0.00001; local v; for _,q in ipairs(p) do if q[1]<=x then v=q[2] end end
    assert((v or nil)==R.Pick(l,x), max.." "..x); n=n+1 end end end
end)

local function play(class, old)
  -- Mock game: health is a poisoned value that errors on any maths or comparison.
  local fight,alt,clock=false,false,0; local frames,binds={}, {}
  local function boom() error("touched a secret value",2) end
  local P={__add=boom,__sub=boom,__mul=boom,__div=boom,__lt=boom,__le=boom,__concat=boom,__unm=boom}
  local function secret(v) return setmetatable({v=v},P) end
  issecretvalue=function(v) return getmetatable(v)==P end
  local hp={player=1,party1=1,party2=1}; local focus,target=nil,"boss"
  local unfit={} -- units that are dead
  SecureCmdOptionParse=function(s) assert(s=="[@focus,help,nodead] 1",s); return focus and not unfit[focus] and "1" or nil end
  SecureHandlerWrapScript=function(b,script,header,body) assert(not fight and script=="OnClick" and header==SteamyHealz_Hold); b.wrap=body end
  local M={}; M.__index=function(t,k) return M[k] or (k:match("^%u") and k~="CloseButton" and function() return nil end) or nil end
  local function new(kind,name) local f=setmetatable({kind=kind,attr={},scr={},shown=true,name=name},M); frames[#frames+1]=f; if name then _G[name]=f end; return f end
  function M:CreateTexture() return new"tex" end
  function M:CreateFontString() return new"fs" end
  function M:GetStatusBarTexture() self.t=self.t or new"tex"; return self.t end
  function M:SetAttribute(k,v) assert(not fight or secure,"attribute set in combat"); self.attr[k]=v end
  function M:GetAttribute(k) return self.attr[k] end
  function M:Execute(body) self:Snippet(body) end
  -- The game runs snippets itself, in a fight too: only there may bindings change.
  function M:Snippet(body,down)
    assert(self.kind~="Frame" or body:find"steamytest"); local was=secure; secure=true
    local h={ClearBindings=function() layer={} end,SetBindingClick=function(_,p,k,n) assert(p==true and _G[n],n); layer[k]=n end,
      SetBinding=function(_,p,k,c) assert(p==true); layer[k]=c end,GetAttribute=function(_,k) return self.attr[k] end,
      SetAttribute=function(_,k,v) self.attr[k]=v end,RunAttribute=function(_,k) self:Snippet(self.attr[k]) end}
    local env={self=h,down=down}; local fn=assert(loadstring(body)); setfenv(fn,env); fn(); secure=was
  end
  function M:SetScript(k,f) self.scr[k]=f end
  function M:SetText(t) self.text=t end
  function M:SetVertexColor(r,g,b,a) self.col={r,g,b,a} end
  function M:HookScript(k,f) local was=self.scr[k]; self.scr[k]=function(...) if was then was(...) end; f(...) end end
  function M:Show() self.shown=true; if self.scr.OnShow then self.scr.OnShow(self) end end
  function M:Hide() self.shown=false; if self.scr.OnHide then self.scr.OnHide(self) end end
  function M:SetShown(v) if v then self:Show() else self:Hide() end end
  function M:IsShown() return self.shown end
  CreateFrame=function(k,n) return new(k,n) end; UIParent=new"Frame"; SlashCmdList={}; date=function() return "" end
  Enum={SpellBookSpellBank={Player=0},SpellBookItemType={Spell=1},LuaCurveType={Step=1},PowerType={Mana=0}}
  InCombatLockdown=function() return fight end; IsAltKeyDown=function() return alt end; GetTime=function() return clock end
  GetBuildInfo=function() return "1.60.1","71619" end
  C_CVar={v={GamePadEmulateShift="PADLTRIGGER",GamePadEmulateAlt="NONE"},GetCVar=function(k) return C_CVar.v[k] end,SetCVar=function(k,v) C_CVar.v[k]=v end}
  InputUtil={IsGamepadUIEnabled=function() return true end}
  local S={[2050]={"Lesser Heal","Heal your target for 46 to 56.",30},[2055]={"Heal","Heal your target for 295 to 341.",155},[6064]={"Heal","Heal your target for 712 to 804.",305},[2060]={"Greater Heal","Heals for 1,200 to 1,400.",455},[139]={"Renew","Heals 45 over 15 sec.",30},[17]={"Power Word: Shield","Absorbs 44.",45}}
  S[1243]={"Power Word: Fortitude","x",60}; S[21562]={"Prayer of Fortitude","x",60}; S[588]={"Inner Fire","x",10}
  S[527]={"Dispel Magic","x",80}; S[528]={"Cure Disease","x",50}
  local ids={2050,2055,6064,2060,139,17,1243,588,527}
  local OTHER={PALADIN={[635]={"Holy Light","Heals for 40 to 50.",35},[639]={"Holy Light","Heals for 160 to 190.",110},[647]={"Holy Light","Heals for 310 to 356.",190},[1026]={"Holy Light","Heals for 500 to 560.",275},
     [19750]={"Flash of Light","Heals for 62 to 72.",35},[4987]={"Cleanse","x",60},[633]={"Lay on Hands","x",0},[19742]={"Blessing of Wisdom","x",30}},
   SHAMAN={[331]={"Healing Wave","Heals for 36 to 47.",25},[332]={"Healing Wave","Heals for 69 to 83.",45},[8004]={"Lesser Healing Wave","Heals for 170 to 195.",105},[526]={"Cure Poison","x",40},[2870]={"Cure Disease","x",40},[5394]={"Healing Stream Totem","x",40},[408510]={"Water Shield","x",0}},
   DRUID={[774]={"Rejuvenation","Heals the target for 32 over 12 sec.",25},[8936]={"Regrowth","Heals a friendly target for 93 to 107 and another 98 over 21 sec.",120},[5185]={"Healing Touch","Heals for 40 to 55.",25},[5186]={"Healing Touch","Heals for 195 to 243.",110},[18562]={"Swiftmend","x",90},[2782]={"Remove Curse","x",40},[8946]={"Cure Poison","x",40},[1126]={"Mark of the Wild","x",20}}}
  if OTHER[class] then ids={}; for id,v in pairs(OTHER[class]) do S[id]=v; ids[#ids+1]=id end; table.sort(ids) end
  local mana=900; local buffs={}; UnitPower=function() return fight and secret(mana) or mana end; UnitPowerMax=function() return 1000 end
  UnitIsConnected=function() return true end; UnitIsVisible=UnitIsConnected; UnitIsDeadOrGhost=function(u) return unfit[u=='focus' and focus or u] or false end
  C_Spell={GetSpellCooldownDuration=function(i) return secret(i) end,GetSpellInfo=function(i) return {castTime=S[i][2]:find"^Heal[s ].* to " and 2000 or 0} end,GetSpellName=function(i) return S[i] and S[i][1] end,GetSpellDescription=function(i) return S[i][2] end,GetSpellPowerCost=function(i) return {{type=0,cost=S[i][3]}} end}
  -- Range: the heal's own answer when the game gives one, else the group's, secret in a fight
  local reach,near={},{}; C_Spell.IsSpellInRange=function(i,u) assert(S[i]); return reach[u] end
  UnitInRange=function(u) local a,b=near[u]~=false,near[u]~=nil; if fight then return secret(a),secret(b) end; return a,b end
  function M:SetAlpha(a) self.alpha=a end
  -- The game's aura container: makes the buttons once, then keeps everything to itself
  function M:GetFrameLevel() return 1 end
  function M:AddAuraSlot(k,f,o) assert(self.kind=="AuraContainer" and f=="HARMFUL" and not fight); local b=new"AuraButton"; o.initializeFrame(b)
   self.slots=self.slots or {}; self.slots[k]={types=o.candidateFilters.includeDispelTypes,on=true} end
  function M:SetAuraSlotEnabled(k,on) assert(not fight); self.slots[k].on=on end
  function M:SetUnit(u) assert(not fight and type(u)=="string"); self.unit=u end
  function M:SetAlphaFromBoolean(v,a,b) if getmetatable(v)==P then v=v.v end; assert(type(v)=="boolean"); self.alpha=v and a or b end
  C_SpellBook={GetNumSpellBookSkillLines=function() return 1 end,GetSpellBookSkillLineInfo=function() return {itemIndexOffset=0,numSpellBookItems=#ids} end,GetSpellBookItemInfo=function(i) return {spellID=ids[i],itemType=1,name=S[ids[i]][1],subName=""} end,IsSpellKnown=function(i) return S[i]~=nil end}
  UnitExists=function(u) return hp[u]~=nil end; UnitHealthMax=function() return 3000 end; UnitHealth=function(u) return secret(hp[u]) end
  UnitName=function(u) return u=="party1" and "Tanky" or u end; UnitGUID=function() return target end
  UnitIsUnit=function(a,b) return focus==b end; UnitGroupRolesAssigned=function(u) return u=="party2" and "TANK" or "DAMAGER" end
  CreateColor=function(r,g,b,a) return {r=r,g=g,b=b,a=a,GetRGBA=function() return r,g,b,a end} end
  C_CurveUtil={CreateColorCurve=function() local c={p={}}; function c:SetType() end; function c:AddPoint(x,y) self.p[#self.p+1]={x,y} end
   function c:Evaluate(x) local v; for _,q in ipairs(self.p) do if q[1]<=x then v=q[2] end end return v end; return c end}
  UnitHealthPercent=function(u,_,c) return c:Evaluate(hp[u]) end
  C_UnitAuras={GetAuraDataBySpellName=function(u,n) assert(not fight); return buffs[u..n] end,GetUnitAuraBySpellID=function(_,id) if fight then return end; return (id==139 or id==774) and {expirationTime=clock+12,duration=12} or nil end,GetUnitAuraInstanceIDs=function() error"hidden in a fight" end}
  ClearOverrideBindings=function() assert(not fight); binds={} end
  SetOverrideBindingClick=function(_,_,k,n) assert(not fight); binds[k]=n end
  GetBindingText=function(k) return k end
  local function opened() return SteamyHealzSettings and SteamyHealzSettings.shown end
  local oldOn=old; C_AddOns={GetAddOnMetadata=function() return "9.9" end,IsAddOnLoaded=function(a) assert(a=="GoingGraceful"); return oldOn end,DisableAddOn=function(a) assert(a=="GoingGraceful"); oldOn=false end}
  local reloaded; ReloadUI=function() reloaded=true end; UnitLevel=function() return 40 end; local said; print=function(t) said=t end
  UnitClass=function(u) local c=u=="player" and class or u=="party2" and "WARRIOR" or "MAGE"; return c,c end
  local dungeon,core=false,true
  IsInInstance=function() return dungeon,dungeon and "party" or "none" end; IsInGroup=function() return true end
  GamepadSharedUtility={InputBindingManager={IsOnlyCoreBindingSetActive=function() return core end}}
  GetBindingAction=function(k) local b=layer[k] or binds[k]; if b then return _G[b] and "CLICK "..b..":LeftButton" or b end return core and (k:find"-" and "" or "GAME_"..k) or "WINDOW_"..k end
  SetOverrideBinding=function(_,_,k,c) assert(not fight); binds[k]=c end
  local icon; LibStub=function(n) return n=="LibDBIcon-1.0" and {IsRegistered=function() return icon~=nil end,Register=function(_,k,o,save) assert(k=="SteamyHealz" and save.hide==false); icon=o end}
   or {NewDataObject=function(_,_,o) return o end} end
  local ns={}; for _,f in ipairs(T.files()) do T.load(f,ns) end
  SteamyHealzDB=not old and {started=true,hold=nil,auto=nil,minimap={hide=false},best={},log={"old"}} or nil; SteamyHealzCharDB=nil; GoingGracefulDB=old and {hold="F9",auto=true,best={easy=70},places={players={x=5,y=6,scale=1.2}},log={"old"}} or nil
  local ev; for _,f in ipairs(frames) do if f.scr.OnEvent then ev=f end end
  ev.scr.OnEvent(ev,"PLAYER_LOGIN")
  if class=="MAGE" then assert(not SteamyHealzCharDB and not icon and next(binds)==nil and not ev.scr.OnUpdate,"does nothing for others")
   SlashCmdList.STEAMYHEALZ(); assert(said:find"for priests"); return end
  local function answer(t) for _,f in ipairs(frames) do if f.kind=="Button" and f.text==t then f.scr.OnClick(f) end end end
  if not old then
    -- Asked once per character: nothing happens before a yes, and a no lasts
    assert(SteamyHealzQuestion.shown and not icon and next(binds)==nil and not ev.scr.OnUpdate,"asks first")
    answer"No"; assert(SteamyHealzCharDB.on==false and not icon and not reloaded and not SteamyHealzQuestion.shown)
    SlashCmdList.STEAMYHEALZ(); assert(SteamyHealzQuestion.shown,"/steamy asks again")
    fight=true; answer"Yes, I heal"; assert(not icon and said:find"when this fight is over"); fight=false; ev.scr.OnEvent(ev,"PLAYER_REGEN_ENABLED"); assert(icon,"starts after the fight")
  end
  local function run(s) for _=1,s*20 do clock=clock+.05; ev.scr.OnUpdate(ev,.05) end end
  if old then
    -- The addon under its old name is still on: wait, then take its settings along
    assert(SteamyHealzTakeover.shown and not icon and next(binds)==nil and not ev.scr.OnUpdate,"waits for the old addon")
    SteamyHealzTakeover:Hide(); SlashCmdList.STEAMYHEALZ(); assert(SteamyHealzTakeover.shown)
    GoingGracefulDB.hold="F8"; for _,f in ipairs(frames) do if f.kind=="Button" and f.text=="Turn off and reload" then f.scr.OnClick(f) end end
    assert(reloaded and not oldOn,"the old one is off")
    local db=SteamyHealzDB; assert(db.hold=="F8" and db.auto and db.best.easy==70 and db.places.players.x==5 and db.places~=GoingGracefulDB.places)
    local again={}; for _,f in ipairs(T.files()) do T.load(f,again) end
    for _,f in ipairs(frames) do if f.scr.OnEvent then ev=f end end
    ev.scr.OnEvent(ev,"PLAYER_LOGIN"); answer"Yes, I heal"; run(1); assert(icon and binds.F8=="SteamyHealz_Hold" and SteamyHealzCharDB.started and SteamyHealzCharDB.best.easy==70 and SteamyHealzCharDB.places~=db.places,"starts with the old Hold button")
    -- Turned on once more: our own settings stay
    db=SteamyHealzCharDB; db.hold="F7"; oldOn=true; again={}; for _,f in ipairs(T.files()) do T.load(f,again) end
    for _,f in ipairs(frames) do if f.scr.OnEvent then ev=f end end
    ev.scr.OnEvent(ev,"PLAYER_LOGIN"); assert(db.hold=="F7","copied only once"); return
  end
  local function setting(l) for _,i in ipairs(ns.Windows.Items()) do if i.label==l then return i end end end
  local function setHold(k) setting"Hold button".set(k); run(1) end
  local function click(t) for _,f in ipairs(frames) do if f.kind=="Button" and f.text==t then f.scr.OnClick(f) end end end
  local function hold(down) assert(binds[SteamyHealzCharDB.hold]=="SteamyHealz_Hold","hold key is bound")
   SteamyHealz_Hold:Snippet(SteamyHealz_Hold.attr._onclick,down); SteamyHealz_Hold.scr.OnClick(SteamyHealz_Hold,"LeftButton",down) end
  local function press(k) local b=_G[assert(layer[k],k)]; if b.scr.PreClick then b.scr.PreClick(b,"LeftButton",true) end
   if b.attr.type=="focus" then focus=b.attr.unit end; if b.scr.PostClick then b.scr.PostClick(b,"LeftButton",true) end
   if b.wrap then local fn=assert(loadstring(b.wrap)); setfenv(fn,{self=b,SecureCmdOptionParse=SecureCmdOptionParse}); if fn()==false then return "held back" end end
   if b.attr.type=="spell" then assert(b.attr.spell,"no spell on "..k); ev.scr.OnEvent(ev,"UNIT_SPELLCAST_SENT","player",UnitName(focus).." Surname","g",b.attr.spell); ev.scr.OnEvent(ev,"UNIT_SPELLCAST_SUCCEEDED","player","g",b.attr.spell) end end
  local function shows(x) for _,f in ipairs(frames) do if f.shown and type(f.text)=="string" and f.text:find(x,1,true) then return true end end end
  if class~="PRIEST" then
    -- The other classes: their own setup, marks, Ready check and Practice
    setHold"PADRSTICK"; local d=ns.display; local setup=SteamyHealzCharDB.setup
    local want=({PALADIN={A=19750,X=647,B=1026,L3=4987,View=633},SHAMAN={A=8004,X=331,B=332,Y=5394,L3=526,View=2870},DRUID={A=774,X=8936,B=5186,Y=18562,L3=2782,View=8946}})[class]
    for _,k in ipairs(ns.Spells.SLOTS) do local b=_G["SteamyHealz_Cast"..k]; assert(b.attr.spell==want[k],class.." "..k..": "..tostring(b.attr.spell)); assert(d.heals[k].shown==(want[k]~=nil)) end
    hold(true); for _,k in ipairs(ns.Spells.SLOTS) do local pad=({A="PAD1",X="PAD3",B="PAD2",Y="PAD4",L1="PADLSHOULDER",L3="PADLSTICK",View="PADBACK"})[k]; assert((layer[pad]~=nil)==(want[k]~=nil),"an empty button stays the game's: "..k) end; hold(false)
    local slots=d.boxes.up.auras.slots; local on={}; for k,v in pairs(slots) do if v.on then on[#on+1]=k end end; table.sort(on)
    assert(table.concat(on," ")==({PALADIN="disease magic poison",SHAMAN="disease poison",DRUID="curse poison"})[class],table.concat(on," "))
    assert(d.info.text:find(({PALADIN="Blessing: ",SHAMAN="Water Shield",DRUID="Mark of the Wild: "})[class],1,true),d.info.text)
    if class=="SHAMAN" then assert(SteamyHealz_CastY.attr.unit=="player" and SteamyHealz_CastA.attr.unit=="focus","a totem is cast on yourself") end
    fight=true; hold(true); press"PADDUP"; press"PAD1"; press"PAD3"; run(.2)
    if class=="DRUID" then assert(d.boxes.up.timers[1].text:find"^A 12" and d.boxes.up.timers[2].text:find"^X 21",d.boxes.up.timers[2].text) end
    hold(false); fight=false; run(1); for _,l in ipairs(ns.Lines()) do assert(not l:find"FAIL",l) end
    GetUnitSpeed=function() return 0 end; ns.StartPractice"easy"; run(.2); hold(true)
    for _,k in ipairs{"PADDUP","PAD2","PAD1","PAD4","PADLSTICK"} do local b=_G[layer[k] or ""]; if b then b.scr.OnClick(b); run(4) end end
    assert(shows"PRACTICE"); hold(false); run(95); assert(SteamyHealzPractice.shown)
    local text=ns.Report.Text(); assert(text:find(class..", level 40",1,true) and text:find(({PALADIN="Holy Light: 635=45 639=175",SHAMAN="Healing Wave: 331=41.5 332=76",DRUID="Healing Touch: 5185=47.5 5186=219"})[class],1,true),text)
    return
  end
  -- R5 arrives as a keyboard key; it is learned by pressing it
  run(1); assert(not next(layer) and not next(binds),"no hold button, no bindings")
  local function learn(...) setHold"ask"; local c
   for _,f in ipairs(frames) do if f.scr.OnKeyDown then c=f end end
   assert(c.shown); for _,k in ipairs{...} do c.scr.OnKeyDown(c,k) end; run(1); return c.shown end
  assert(SteamyHealzPractice.shown,"shows itself the first time")
  assert(learn("LSHIFT"),"a modifier is refused"); run(16)
  assert(not learn("PAD2") and not SteamyHealzCharDB.hold,"B cancels")
  assert(not learn("F10") and SteamyHealzCharDB.hold=="F10"); assert(binds.F10 and binds["CTRL-F10"]=="SteamyHealz_Hold")
  assert(setting"Hold button".options[1].key=="F10","a learned key is in the list")
  icon.OnClick(); assert(not SteamyHealzPractice.shown,"the minimap icon opens and closes Practice")
  -- Ready check: only between fights
  run(1); assert(ns.display.info.text:find("Fortitude: ",1,true) and ns.display.info.text:find("you",1,true) and ns.display.info.text:find("Inner Fire",1,true))
  for u in pairs(hp) do buffs[u..(u=="party1" and "Prayer of Fortitude" or "Power Word: Fortitude")]=1 end; buffs["playerInner Fire"]=1
  run(1); assert(ns.display.info.text=="","all well: "..ns.display.info.text); mana=420; run(1); assert(ns.display.info.text:find("Drink (42% mana)",1,true))
  ev.scr.OnEvent(ev,"PLAYER_REGEN_DISABLED"); assert(ns.display.info.text=="","gone as a fight starts"); mana=900
  run(2); fight=true; hp.party2=.3; hp.party1=.7; hold(true); run(2)
  press"PADDUP"; assert(focus=="party2","tank is on up"); press"PAD2"; press"PADDRIGHT"; assert(focus=="party1"); press"PAD1"; press"PAD3"; press"PAD4"; press"PADLSHOULDER"
  press"PADRSHOULDER"; assert(focus=="player"); press"PADDUP"; press"PADDUP"; run(1)
  for _,l in ipairs(ns.Lines()) do assert(not l:find"FAIL",l) end
  hold(false); assert(not next(layer),"letting go in a fight gives the pad back"); fight=false; run(1)
  setHold"PADRSHOULDER"; assert(binds.PADRSHOULDER and not binds.F10); hold(true)
  assert(layer.PADRSTICK=="SteamyHealz_Pickself" and not layer.PADRSHOULDER,"yourself moves to R3"); hold(false)
  setHold"PADLSHOULDER"; hold(true); assert(layer.PADRSTICK=="SteamyHealz_CastL1" and layer.PADRSHOULDER=="SteamyHealz_Pickself"); hold(false)
  fight=true; setHold"PADRSTICK"; assert(binds.PADLSHOULDER,"never changes in a fight"); fight=false; run(1)
  assert(binds.PADRSTICK); learn"F10"
  -- Timers: Renew's rest and the shield wait, in a fight on our own clock
  run(20); local bx; bx=ns.display.boxes.self
  assert(bx and bx.timers[1].text=="","nothing runs")
  local dim=ns.display.panel; local alpha; dim.SetAlpha=function(_,a) alpha=a end; run(.2); assert(alpha==0.4,"faded"); hold(true); run(.2); assert(alpha==1,"bright while held"); fight=true; press"PADRSHOULDER"; press"PAD4"; press"PADLSHOULDER"; run(1)
  assert(SteamyHealzCharDB.lasts[139]==12,"learned after the first fight")
  assert(bx.timers[1].text:find"^Y 1[12]$" and bx.timers[2].text:find"^L1 1[45]$",tostring(bx.timers[1].text)); assert(ns.display.heals.Y.label.text:find"^1[12] s$")
  ev.scr.OnEvent(ev,"SPELL_UPDATE_COOLDOWN"); run(16); assert(bx.timers[1].text=="" and ns.display.heals.Y.label.text=="Renew")
  fight=false; press"PAD4"; run(1); assert(bx.timers[1].text:find"^Y 1"); hold(false)
  for _,l in ipairs(ns.Lines()) do assert(not l:find"FAIL",l) end
  -- FAR on who the heals can't reach
  local function far(s) run(.2); local b=ns.display.boxes[s]; return b.far.shown and b.far.alpha==1 and b.farMark.alpha==1 end
  for _,f in ipairs{false,true} do fight=f
   reach,near={},{}; assert(not far"up" and not far"right" and not far"self","no answer, no mark")
   reach.party2=false; reach.party1=true; near.party1=false; assert(far"up" and not far"right","the heal's own range wins")
   reach={}; near={party2=true,party1=false}; assert(not far"up" and far"right" and not far"self","the group's range, hidden or not")
   near.party1=true; assert(not far"right","back in range") end
  reach.party1=secret(true); near.party1=false; assert(far"right","a hidden spell answer is not used"); reach,near={},{}; fight=false; run(1)
  assert(table.concat(ns.Lines(),"\n"):find("FAR was shown",1,true))
  local ask=UnitInRange; UnitInRange=function() error"no range" end; assert(not far"right"); assert(table.concat(ns.Lines(),"\n"):find"FAIL|r  Range"); UnitInRange=ask
  -- Dispels: the game shows the marks, by type, for the spells you know
  do local b=ns.display.boxes.up; local a=b.auras; assert(a.unit=="party2" and a.slots.magic.types.Magic and a.slots.disease.types.Disease)
   assert(a.slots.magic.on and not a.slots.disease.on and not ns.display.heals.View.shown and ns.display.heals.L3.shown,"only what you can remove")
   assert(b.markTexts.magic[2].text=="L3" and b.real.shown); hold(true); assert(layer.PADLSTICK=="SteamyHealz_CastL3" and not layer.PADBACK,"View stays the game's")
   fight=true; press"PADDUP"; press"PADLSTICK"; hold(false); fight=false; run(1); assert(table.concat(ns.Lines(),"\n"):find("PASS|r  6 Dispels cast in fights: Dispel Magic (magic) 1",1,true))
   ids[#ids+1]=528; ev.scr.OnEvent(ev,"SPELLS_CHANGED"); run(1); assert(not a.slots.disease.on and #ns.Offer()==1,"offered, not taken"); ns.AcceptOffer(); run(1); assert(a.slots.disease.on and ns.display.heals.View.shown); hold(true); assert(layer.PADBACK=="SteamyHealz_CastView"); hold(false)
   setHold"PADLSTICK"; assert(b.markTexts.magic[2].text=="R3"); hold(true); assert(layer.PADRSTICK=="SteamyHealz_CastL3"); hold(false); learn"F10" end
  -- Max health hidden for a moment: the last known one counts
  do local was=UnitHealthMax; UnitHealthMax=function() return secret(1) end; ev.scr.OnEvent(ev,"GROUP_ROSTER_UPDATE"); run(1); UnitHealthMax=was
   assert(table.concat(ns.Lines(),"\n"):find"the last known one is used"); hp.party2=.75; run(.2); assert(ns.display.boxes.up.glyphs.medium.shown.col[4]==0 and ns.display.boxes.up.glyphs.small.shown.col[4]==1); hp.party2=.3; run(1) end
  -- Auto: off until asked for, and only in a dungeon group
  dungeon=true; run(1); assert(not layer.PADDUP,"off by default")
  setting"Auto in dungeons".set(true); run(1)
  assert(layer.PADDUP=="SteamyHealz_Pickup" and layer.PAD1=="SteamyHealz_CastA" and layer["SHIFT-PAD1"]=="GAME_PAD1")
  hold(true); assert(not layer.PADDUP and layer.PADFORWARD,"holding gives the normal buttons"); hold(false); assert(layer.PADDUP)
  core=false; run(1); assert(not layer.PADDUP,"an open window keeps the D-pad")
  -- 1.60.2 tells it another way; without that, the window that has the pad does
  do local was=GamepadSharedUtility; GamepadSharedUtility={}
   local function sees(what) core=true; run(1); assert(layer.PADDUP,what); core=false; run(1); assert(not layer.PADDUP,what..": an open window keeps the D-pad") end
   import=function(n) assert(n=="Blizzard_GamepadInputStack"); return {IsOnlyCoreBindingSetActive=function() return core end} end; sees"1.60.2"
   import=nil; GamepadMode={FrameControlsManager=setmetatable({},{__index=function(_,k) if k=="isUIFocused" then return not core end end})}; sees"no import"
   GamepadMode=nil; GamepadSharedUtility=was; run(1) end
  ev.scr.OnEvent(ev,"PLAYER_REGEN_DISABLED"); fight=true
  assert(layer.PADDUP=="SteamyHealz_Pickup","ready as a fight starts"); run(1)
  fight=false; core=true; run(1); assert(layer.PADDUP); hold(true); dungeon=false; run(1)
  assert(binds.F10,"the hold key stays bound while it is down"); hold(false)
  assert(not layer.PADDUP,"leaving the dungeon goes back to holding"); hold(true); assert(layer.PADDUP); hold(false)
  -- Practice: own buttons, no real spell, a score, and a real fight ends it
  local realFocus=focus; local speed=0; GetUnitSpeed=function() return speed end
  local function sim(k) local b=_G[assert(layer[k],k)]; assert(b.name:find"^SteamyHealz_Sim" and not b.attr.type,k.." casts nothing real"); b.scr.OnClick(b) end
  setting"Auto in dungeons".set(false); run(1)
  -- Moving the display: D-pad, L1/R1, A; a fight cancels it
  SteamyHealzCharDB.places={}; ns.Windows.ShowSettings(); setting"Place and size".run()
  assert(not opened() and shows"D-pad: move" and shows"100%" and shows"Reset")
  local function key(k,t) run(t or .4); local b=_G[assert(binds[k],k)]; assert(b.name:find"^SteamyHealz_Move",k); b.scr.OnClick(b,"LeftButton",true); if binds[k] then b.scr.OnClick(b,"LeftButton",false) end end
  key("PAD1",0); assert(not opened(),"the A that pressed Move doesn't save"); run(1)
  assert(far"left" and not far"up","the made-up group shows one too far"); assert(ns.display.boxes.down.madeUp.magic.shown and not ns.display.boxes.down.real.shown)
  local mv; for _,f in ipairs(frames) do if f.grips then mv=f end end; local function at(n) return SteamyHealzCharDB.places[n] end
  binds={}; mv.scr.OnUpdate(mv); assert(binds.PADDUP,"taken back when the game's bindings return")
  SteamyHealz_MoveRIGHT.scr.OnClick(nil,nil,true); clock=clock+.4; for _=1,5 do clock=clock+.031; mv.scr.OnUpdate(mv) end
  SteamyHealz_MoveRIGHT.scr.OnClick(nil,nil,false); local x1=mv.places.players.x; clock=clock+1; mv.scr.OnUpdate(mv); assert(x1==60 and mv.places.players.x==x1,"held keeps moving, let go stops: "..x1)
  key"PADDUP"; key"PADRSHOULDER"; assert(shows"105%" and not mv.places.heals,"the heals follow the players"); key"PAD4"; key"PADDDOWN"; click"+"; click"+"; click"Save"
  assert(opened() and at"players".x==60 and at"players".y==10 and math.abs(at"players".scale-1.05)<.001,"players moved and bigger")
  assert(at"heals".y==-10 and math.abs(at"heals".scale-at"players".scale)>.001,"heals on their own"); run(1); assert(not binds.PADDUP and binds.F10,"the pad is the game's again")
  local was=SteamyHealzCharDB.places; setting"Place and size".run(); key"PADDUP"; key"PAD2"; assert(SteamyHealzCharDB.places==was and at"players".y==10,"B keeps the old place")
  setting"Place and size".run(); mv.grips.heals.scr.OnMouseDown(); mv.grips.heals.scr.OnDragStart(); mv.grips.heals.scr.OnDragStop(); click"Cancel"; assert(SteamyHealzCharDB.places==was)
  setting"Place and size".run(); key"PAD4"; key"PAD3"; key"PAD1"; assert(at"players" and not at"heals","X puts the heals back beside the players"); was=SteamyHealzCharDB.places
  ns.Windows.HideSettings(); setting"Place and size".run(); ev.scr.OnEvent(ev,"PLAYER_REGEN_DISABLED"); assert(not opened() and not binds.PADDUP and SteamyHealzCharDB.places==was,"a fight cancels it"); run(1)
  hold(true); assert(layer.PADDUP=="SteamyHealz_Pickup","real buttons after moving"); hold(false)
  setting"Practice".run(); assert(SteamyHealzPractice.shown and shows"No run yet")
  click"Easy"; assert(not SteamyHealzPractice.shown,"the window makes way"); run(9)
  assert(shows"Hold F10 and press"); hold(true); run(1); assert(shows"Keep holding")
  sim"PADDUP"; sim"PAD1"; run(1); assert(shows"PRACTICE" and shows"no heal needed yet","a press is judged at once")
  run(2); assert(shows"R1" and shows"Brakka" and ns.display.boxes.up.classFile=="WARRIOR" and shows"Medium","the buttons are explained")
  local lit; for _=1,200 do if lit then break end run(.1); for _,k in ipairs{"A","X","B"} do lit=lit or ns.display.heals[k].lit.col[4]==1 end end
  assert(lit,"the needed heal lights up in the list")
  sim"PAD4"; run(2); assert(shows"Y 1","Renew counts down in practice"); sim"PAD4"; run(.2); assert(shows"Renew still had"); assert(focus==realFocus,"focus untouched"); run(90)
  assert(SteamyHealzPractice.shown and shows"Last run: Easy" and shows"Right heal","score after the run"); assert(SteamyHealzCharDB.last.presses==1 and not SteamyHealzCharDB.best.easy,"one press is no best score"); hold(false); assert(not layer.PADDUP)
  click"Easy"; run(62); assert(SteamyHealzPractice.shown,"never stuck in practice")
  click"Hard"; run(1); ev.scr.OnEvent(ev,"PLAYER_REGEN_DISABLED"); fight=true
  hold(true); assert(layer.PADDUP=="SteamyHealz_Pickup" and not SteamyHealzPractice.shown,"a real fight brings the real buttons"); hold(false); run(1); fight=false; run(1)
  ev.scr.OnEvent(ev,"PLAYER_REGEN_ENABLED"); assert(table.concat(SteamyHealzCharDB.log,"\n"):find("PASS  4 Heals",1,true),"results are logged")
  -- The Settings window's own buttons
  SteamyHealzPractice:Hide(); ns.Windows.ShowSettings(); assert(shows"Hold button" and shows"Automatic" and shows"Tanky")
  click"R3"; run(1); assert(SteamyHealzCharDB.hold=="PADRSTICK" and binds.PADRSTICK); click"Tanky"; run(1); assert(SteamyHealzCharDB.tank=="Tanky" and ns.display.boxes.up.auras.unit=="party1")
  do local n=0; local lib=LibStub; LibStub=function(x) local l=lib(x); l.Hide=function() n=n-1 end; l.Show=function() n=n+1 end; return l end
   setting"Minimap icon".set(false); assert(n==-1 and SteamyHealzCharDB.minimap.hide and not setting"Minimap icon".get()); setting"Minimap icon".set(true); assert(n==0 and not SteamyHealzCharDB.minimap.hide) end
  -- The Buttons window: your own spell, an exact rank, empty, and back to recommended
  local function castOf(k) return _G["SteamyHealz_Cast"..k].attr.spell end
  local function clickPart(t) for _,f in ipairs(frames) do if f.kind=="Button" and f.shown and type(f.text)=="string" and (f.text==t:sub(2) or f.text:find(t,1,true)) then return f.scr.OnClick(f) end end; error("no button "..t) end
  learn"F10"; ns.Windows.ShowSettings(); setting"Buttons".run(); assert(not opened() and SteamyHealzButtons.shown and shows"Greater Heal" and castOf"A"==2055 and castOf"X"==6064 and castOf"B"==2060)
  clickPart"A|r"; clickPart"Greater Heal"; run(1); assert(castOf"A"==2060 and SteamyHealzCharDB.setup.A.own and shows"your choice")
  clickPart"B|r"; clickPart"=Heal"; assert(shows"Highest rank" ); clickPart"318"; run(1); assert(castOf"B"==2055,tostring(castOf"B"))
  assert(ns.display.boxes.up.glyphs.big.label=="A" and ns.display.boxes.up.glyphs.medium.label=="X" and ns.display.boxes.up.glyphs.small.label=="B","the letter follows the button")
  clickPart"L1|r"; clickPart"Empty"; run(1); assert(not castOf"L1" and not ns.display.heals.L1.shown); hold(true); assert(not layer.PADLSHOULDER and layer.PAD1,"empty: the game's own"); hold(false)
  fight=true; clickPart"Y|r"; clickPart"Dispel Magic"; run(1); assert(castOf"Y"==139,"not in a fight"); fight=false; run(1); assert(castOf"Y"==527 and ns.display.boxes.up.markTexts.magic[2].text=="Y","after it")
  -- A new rank: B is the player's own, so only the others are offered, and nothing moves by itself
  S[10963]={"Greater Heal","Heals for 1,500 to 1,700.",545}; S[6063]={"Heal","Heal your target for 1,000 to 1,100.",255}; ids[#ids+1]=10963; ids[#ids+1]=6063; said=nil
  ev.scr.OnEvent(ev,"SPELLS_CHANGED"); run(1); assert(said and said:find"better setup" and castOf"X"==6064 and castOf"A"==10963,"your spell follows its highest rank")
  local offer=ns.Offer(); assert(#offer==1 and offer[1].slot=="X" and offer[1].to.exact==6063,"#"..#offer)
  said=nil; ev.scr.OnEvent(ev,"SPELLS_CHANGED"); run(1); assert(not said,"told once"); setting"Buttons".run(); assert(shows"becomes"); clickPart"Use the better setup"; run(1)
  assert(castOf"X"==6063 and castOf"B"==2055 and #ns.Offer()==0 and not shows"becomes")
  clickPart"Reset to recommended"; run(1); assert(castOf"B"==10963 and castOf"Y"==139 and castOf"L1"==17 and not SteamyHealzCharDB.setup.A.own); clickPart"Back to Settings"; assert(opened() and not SteamyHealzButtons.shown)
  -- A heal to someone else: the log says to which spot and what led up to it, no names
  do local db=SteamyHealzCharDB; local from=#db.log; local guids,exists=UnitGUID,UnitExists; UnitExists=function(u) return u=="focus" and focus~=nil or hp[u]~=nil end; local people={party1="g1",party2="g2",player="me"}
   UnitGUID=function(u) return people[u] end; ev.scr.OnEvent(ev,"GROUP_ROSTER_UPDATE"); run(1); hold(true); fight=true; local up,right=SteamyHealz_Pickup.attr.unit,SteamyHealz_Pickright.attr.unit; press"PADDUP"; press"PAD2"
   people[up]="g3"; ev.scr.OnEvent(ev,"GROUP_ROSTER_UPDATE"); focus=right
   ev.scr.OnEvent(ev,"UNIT_SPELLCAST_SENT","player",UnitName(right),"g",SteamyHealz_CastB.attr.spell)
   local text=table.concat(db.log,"\n",from+1)
   for _,want in ipairs{"group changed: someone else on up; picked up","heal meant for up went to right","focus is right","last press B","same player there: no","pick up, focus is up","on up, right"} do assert(text:find(want,1,true),want.." / "..text) end
   assert(not text:find"Tanky" and not text:find"party%d" and not text:find"trailError",text)
   assert(text:find("the picked player: alive and can be healed",1,true),text)
   -- A dead player: the press is dropped and logged once, and the next pick heals again
   focus=up; unfit[up]=true; press"PADDUP"; from=#db.log
   assert(press"PAD2"=="held back" and press"PAD2"=="held back","no heal for the dead"); assert(#db.log==from+1 and db.log[#db.log]:find("B held back: up, dead",1,true),db.log[#db.log])
   SteamyHealz_CastB.attr.unit="player"; assert(press"PAD2"~="held back","your own spells still work"); SteamyHealz_CastB.attr.unit="focus"
   press"PADDRIGHT"; assert(press"PAD2"~="held back"); unfit[up]=nil; press"PADDUP"; assert(press"PAD2"~="held back")
   -- The same spell from the action bar, on yourself: not a wrong heal, no countdown
   clock=clock+5; from=#db.log;
   ev.scr.OnEvent(ev,"UNIT_SPELLCAST_SENT","player",UnitName"player","g",SteamyHealz_CastL1.attr.spell); ev.scr.OnEvent(ev,"UNIT_SPELLCAST_SUCCEEDED","player","g",SteamyHealz_CastL1.attr.spell)
   assert(#db.log==from,db.log[#db.log]); run(1); for _,t in ipairs(ns.display.boxes.up.timers) do assert(not (t.text or ""):find"L1","no countdown: "..tostring(t.text)) end
   press"PADDUP"; press"PAD2"; from=#db.log; ev.scr.OnEvent(ev,"UNIT_SPELLCAST_SENT","player",UnitName(right),"g",SteamyHealz_CastB.attr.spell); assert(db.log[from+1]:find("heal meant for up",1,true),"our own button still counts")
   -- Hidden values never reach a comparison
   UnitGUID=function() return secret"g" end; local same=UnitIsUnit; UnitIsUnit=function() return secret(true) end; local n=UnitName; UnitName=function() return secret"x" end
   ev.scr.OnEvent(ev,"GROUP_ROSTER_UPDATE"); ev.scr.OnEvent(ev,"UNIT_SPELLCAST_SENT","player",secret"x","g",2055)
   SteamyHealz_Pickup.scr.PostClick(SteamyHealz_Pickup,"LeftButton",true); SteamyHealz_CastB.scr.PostClick(SteamyHealz_CastB,"LeftButton",true)
   UnitName,UnitIsUnit,UnitGUID,UnitExists=n,same,guids,exists; assert(not table.concat(db.log,"\n"):find"trailError",table.concat(db.log,"\n"))
   hold(false); fight=false; run(1) end
  -- The report: plain text, and nobody's name in it
  click"Copy report"; assert(not opened() and SteamyHealzReport.shown)
  local text=SteamyHealzReport.edit.text; assert(text:find("Steamy Healz 9.9, game 1.60.1",1,true) and text:find("PASS  4 Heals",1,true) and text:find("login on",1,true),text)
  assert(not text:find("|",1,true) and not text:find"Tanky" and not text:find"party%d",text)
  local e=SteamyHealzReport.edit; e:SetText"typed"; e.scr.OnTextChanged(e,true); assert(e.text==text,"can't be changed"); click"Close"; assert(not SteamyHealzReport.shown)
  reloaded=false; setting"Not healing on this character?".run(); assert(reloaded and SteamyHealzCharDB.on==false)
end

for _, class in ipairs({ "PRIEST", "PALADIN", "SHAMAN", "DRUID", "MAGE", "OLD" }) do
  T.test(class == "OLD" and "Steamy Healz takes over from Going Graceful" or "Steamy Healz in a mock fight as " .. class, function()
    local saved = {}
    for k, v in pairs(_G) do saved[k] = v end
    local ok, err = pcall(play, class == "OLD" and "PRIEST" or class, class == "OLD")
    for k in pairs(_G) do if saved[k] == nil then _G[k] = nil end end
    for k, v in pairs(saved) do _G[k] = v end
    T.ok(ok, tostring(err))
  end)
end

-- The practice group, healed by a bot that follows the boxes, one that spams, and none.
local function practice(level, bot)
  local ns = T.load("SteamyHealz_Sim.lua", T.load("SteamyHealz_Rules.lua"))
  local seed = 7
  local sim = ns.Sim.New({ level = level, random = function() seed = (seed * 16807) % 2147483647 return seed / 2147483647 end,
    players = { { slot = "up", name = "Tank", max = 3000, tank = true }, { slot = "right", name = "R", max = 2000 },
      { slot = "down", name = "D", max = 2000 }, { slot = "left", name = "L", max = 2000 }, { slot = "self", name = "Y", max = 2000 } },
    spells = { small = { kind = "heal", size = "small", amount = 320, cost = 155, cast = 2.5 },
      medium = { kind = "heal", size = "medium", amount = 760, cost = 305, cast = 2.5 },
      big = { kind = "heal", size = "big", amount = 1300, cost = 455, cast = 2.5 },
      renew = { kind = "hot", cost = 170, cast = 0, over = { amount = 500, ticks = 5, every = 3 } },
      shield = { kind = "shield", amount = 400, cost = 200, cast = 0 },
      magic = { kind = "dispel", removes = { "magic" }, cost = 100, cast = 0 },
      disease = { kind = "dispel", removes = { "disease" }, cost = 60, cast = 0 } } })
  local n = 0
  while not sim.over do
    sim:Step(0.05)
    n = n + 1
    if bot and n % 6 == 0 then bot(sim) end
    assert(n < 5000, "never ends")
  end
  return sim
end
local function follow(sim)
  for _, p in ipairs(sim.order) do
    if p.debuff and sim:Asks(p.slot) ~= "big" then sim:Pick(p.slot) sim:Press(p.debuff.kind) return end
  end
  for _, want in ipairs({ "big", "medium", "small" }) do
    for _, p in ipairs(sim.order) do
      if sim:Asks(p.slot) == want then sim:Pick(p.slot) sim:Press(want) return end
    end
  end
end

T.test("practice: following the boxes keeps everyone alive with little waste, on every level", function()
  for _, level in ipairs({ "easy", "normal", "hard" }) do
    local sim = practice(level, follow)
    local s = sim.score
    local said = level .. ": " .. table.concat(sim:Report(), " | ")
    T.ok(s.deaths == 0 and sim.mana > 0, said)
    T.ok(s.wasted / (s.healed + s.wasted) < 0.1, said)
    T.eq(s.size + s.early, 0)
    T.ok(s.debuffs >= 3 and s.removed >= s.debuffs - 1, said)
  end
end)

T.test("practice: spamming the big heal wastes mana, and doing nothing loses the tank", function()
  local spam = practice("normal", function(sim) sim:Pick("up") sim:Press("big") end)
  T.ok(spam.score.wasted > spam.score.healed * 0.3, table.concat(spam:Report(), " | "))
  T.ok(practice("easy").score.deaths > 0, "nobody died without a healer")
end)

T.test("practice: debuffs to remove, only of the kinds you have a spell for", function()
  local ns = T.load("SteamyHealz_Sim.lua", T.load("SteamyHealz_Rules.lua"))
  local s = { kind = "heal", size = "big", amount = 300, cost = 10, cast = 2 }
  local sim = ns.Sim.New({ level = "easy", random = function() return 0 end, players = { { slot = "up", name = "Tank", max = 3000, tank = true } },
    spells = { big = s, magic = { kind = "dispel", removes = { "magic" }, cost = 10, cast = 0 } } })
  while not sim.players.up.debuff do sim:Step(0.05) end
  T.eq(sim.players.up.debuff.kind, "magic")
  sim:Pick("up")
  T.eq(sim:Press("disease"), "you don't know that spell yet")
  T.eq(sim:Press("magic"), nil)
  T.eq(sim.players.up.debuff, nil)
  sim:Step(2)
  T.eq(sim:Press("magic"), "no magic to remove on Tank")
  T.eq(sim:Report()[5], "Debuffs removed: 1 of 1")
end)

T.test("practice: moving cancels a cast for free", function()
  local sim = practice("easy", follow)
  sim.over, sim.time, sim.free, sim.cast = nil, 10, 0, nil
  sim.nextTank, sim.nextOther, sim.nextSpike = 99, 99, 99
  sim:Pick("self")
  T.eq(sim:Press("small"), nil)
  local mana = sim.mana
  sim:Step(0.1, true)
  T.eq(sim.cast, nil)
  T.ok(sim.mana >= mana, "paid for a cancelled cast")
end)

T.test("the healing display stays on the screen, and the Ready check says what is missing", function()
  local ns = T.load("SteamyHealz_Display.lua", T.load("SteamyHealz_Rules.lua"))
  local x, y = ns.Display.Clamp(5000, -5000, 484, 210, 1230, 768)
  T.eq(x, 373) T.eq(y, -279)
  T.eq(ns.Display.Clamp(50, 0, 1400, 210, 1230, 768), 0)
  T.eq(ns.Rules.Ready({ each = "Fortitude", names = {}, mana = 0.6 }), nil)
  T.eq(ns.Rules.Ready({ each = "Fortitude", names = { "Rogue", "you" }, you = "Inner Fire", mana = 0.42 }), "Fortitude: Rogue, you  \194\183  Inner Fire  \194\183  Drink (42% mana)")
end)

T.test("the tank: picked, by role, main tank, then the likeliest class with the most health", function()
  local R = T.load("SteamyHealz_Rules.lua").Rules
  local mage, war, big = { name = "M", class = "MAGE", max = 900 }, { name = "W", class = "WARRIOR", max = 1000 }, { name = "B", class = "WARRIOR", max = 1400 }
  T.eq(R.Tank({ mage, war, big }), 3)
  T.eq(R.Tank({ { name = "D", class = "DRUID", max = 2000 }, war }), 2)
  T.eq(R.Tank({ mage, war, big }, "M"), 1)
  T.eq(R.Tank({ mage, war, big }, "gone"), 3)
  T.eq(R.Tank({ war, { name = "R", class = "DRUID", role = "TANK" } }), 2)
  T.eq(R.Tank({ war, { name = "R", class = "DRUID", main = true } }), 2)
  T.eq(R.Tank({ mage }), nil)
end)

-- The spells of every class -----------------------------------------------------------------
local function spellNs() return T.load("SteamyHealz_Spells.lua", T.load("SteamyHealz_Rules.lua")) end
--- first ID -> ranks, from { id = { amount, ... } }
local function knows(list)
  local out = {}
  for id, amounts in pairs(list) do
    out[id] = {}
    for i, amount in ipairs(amounts) do out[id][i] = { id = i == 1 and id or id * 100 + i, rank = "Rank " .. i, amount = amount, cost = amount } end
  end
  return out
end
local function said(setup)
  local out = {}
  for _, slot in ipairs({ "A", "X", "B", "Y", "L1", "L3", "View" }) do
    local e = setup[slot]
    out[#out + 1] = slot .. "=" .. (e and e.id .. (e.exact and "/" .. e.exact or "") or "-")
  end
  return table.concat(out, " ")
end

T.test("every class: spells are listed once, in a list the window shows", function()
  local Spells = spellNs().Spells
  local lists = {}
  for _, title in ipairs(Spells.LISTS) do lists[title] = true end
  for class, list in pairs(Spells.CLASS) do
    local ids = {}
    for _, e in ipairs(list) do
      T.ok(not ids[e.id] and lists[e.list] and e.short and e.name, class .. " " .. e.name)
      ids[e.id] = true
      T.ok(e.kind ~= "heal" or #e.ranks > 1, e.name .. " has no ranks")
      T.ok(not e.ranks or e.ranks[1] == e.id, e.name .. " starts with another rank")
      T.ok(e.kind ~= "dispel" or #e.removes > 0, e.name)
    end
    for _, buff in pairs(Spells.READY[class]) do for _, id in ipairs(buff.ids) do T.ok(ids[id], class .. " asks for " .. id) end end
  end
end)

T.test("recommended setups grow with the class's spells", function()
  local Spells = spellNs().Spells
  local function check(class, list, want) T.eq(said(Spells.Recommend(class, knows(list))), want, class) end
  check("PALADIN", { [635] = { 45 } }, "A=- X=- B=635 Y=- L1=- L3=- View=-")
  check("PALADIN", { [635] = { 45, 90, 180 }, [1152] = { 0 }, [633] = { 0 } }, "A=635/635 X=635/63502 B=635 Y=- L1=- L3=1152 View=633")
  check("PALADIN", { [635] = { 45, 90, 180, 330 }, [19750] = { 67 }, [1311606] = { 270 }, [1310911] = { 330 }, [4987] = { 0 }, [1152] = { 0 } },
    "A=19750 X=635/63503 B=635 Y=1311606 L1=1310911 L3=4987 View=-")
  check("SHAMAN", { [331] = { 40, 76, 150 }, [5394] = { 0 } }, "A=331/331 X=331/33102 B=331 Y=5394 L1=- L3=- View=-")
  check("SHAMAN", { [331] = { 40, 76, 150 }, [8004] = { 180 }, [5394] = { 0 }, [408521] = { 445 }, [1064] = { 350 }, [526] = { 0 }, [2870] = { 0 } },
    "A=8004 X=331/33102 B=331 Y=408521 L1=1064 L3=526 View=2870")
  check("DRUID", { [5185] = { 47 }, [774] = { 32 }, [8946] = { 0 } }, "A=774 X=- B=5185 Y=- L1=- L3=- View=8946")
  check("DRUID", { [5185] = { 47, 90 }, [8936] = { 100 }, [774] = { 32 }, [18562] = { 0 }, [408120] = { 336 }, [2782] = { 0 }, [8946] = { 0 }, [2893] = { 0 } },
    "A=774 X=8936 B=5185 Y=18562 L1=408120 L3=2782 View=2893")
  check("PRIEST", { [2050] = { 50, 80 }, [2054] = { 318, 758 }, [2060] = { 1300 }, [139] = { 45 }, [17] = { 44 }, [527] = { 0 }, [528] = { 0 }, [552] = { 0 } },
    "A=2054/2054 X=2054/205402 B=2060 Y=139 L1=17 L3=527 View=552")
end)

T.test("the size follows the heal and the letter its button; own buttons are never offered away", function()
  local Spells = spellNs().Spells
  local known = knows({ [635] = { 45, 170, 330, 530 }, [19750] = { 67 }, [1311606] = { 270 }, [4987] = { 0 }, [1152] = { 0 } })
  local slots, sizes = Spells.Resolve("PALADIN", { A = { id = 635 }, B = { id = 19750 }, X = { id = 635, exact = 63503 }, Y = { id = 1311606 },
    L1 = { id = 635 }, L3 = { id = 1152 }, View = { id = 4987 } }, known)
  T.eq(slots.A.size, "big") T.eq(slots.X.size, "medium") T.eq(slots.B.size, "small")
  T.eq(slots.Y.size, nil, "a heal with a cooldown") T.eq(slots.L1.size, nil, "the same heal twice")
  T.eq(sizes.big.slot, "A")
  local off = Spells.Removes(slots)
  T.eq(off.poison, "L3") T.eq(off.magic, "View") T.eq(off.curse, nil)
  local gone, none = Spells.Resolve("PALADIN", { A = { id = 635, exact = 1 }, Y = { id = 1310911 } }, known)
  T.eq(next(gone), nil, "a spell not known") T.eq(none, nil)
  local _, unread = Spells.Resolve("PALADIN", { A = { id = 635 }, B = { id = 19750 } }, { [635] = { { id = 635, cost = 100 } }, [19750] = { { id = 19750, cost = 35 } } })
  T.ok(unread.unread and unread.big.slot == "A", "sorted by cost until the texts are in")
  local offer = Spells.Offer({ A = { id = 1, own = true }, X = { own = true }, B = { id = 3 }, Y = { id = 4 } }, { A = { id = 2 }, X = { id = 2 }, B = { id = 3 }, L1 = { id = 5 } })
  T.eq(#offer, 2) T.eq(offer[1].slot, "Y") T.eq(offer[1].to, nil) T.eq(offer[2].slot, "L1")
end)

T.test("practice plays each kind of spell", function()
  local ns = T.load("SteamyHealz_Sim.lua", T.load("SteamyHealz_Rules.lua"))
  local players = {}
  for i, slot in ipairs({ "up", "right", "down", "left", "self" }) do players[i] = { slot = slot, name = slot, max = 1000, tank = i == 1 } end
  local sim = ns.Sim.New({ level = "easy", random = function() return 0 end, players = players, spells = {
    regrowth = { kind = "heal", size = "big", amount = 100, cost = 1, cast = 2, over = { amount = 70, ticks = 7, every = 3 } },
    swift = { kind = "burst", needsTimer = true, cooldown = 15, cost = 1, cast = 0 },
    shock = { kind = "burst", lights = true, amount = 50, cooldown = 10, cost = 1, cast = 0 },
    vigil = { kind = "vigil", amount = 200, cooldown = 6, cost = 1, cast = 1.5 },
    chain = { kind = "party", jumps = true, amount = 100, cost = 1, cast = 2.5 },
    totem = { kind = "other", cost = 1, cast = 0 },
    cleanse = { kind = "dispel", removes = { "magic", "poison" }, cost = 1, cast = 0 } } })
  sim.nextTank, sim.nextOther, sim.nextSpike, sim.nextDebuff, sim.mana = 999, 999, 999, 999, 999
  local function hurt() for _, p in ipairs(sim.order) do p.hp = 500 end end
  local up, right = sim.players.up, sim.players.right
  sim:Pick("up")
  T.eq(sim:Press("totem"), "no effect in Practice")
  T.eq(sim:Press("swift"), "needs a heal over time on up")
  hurt()
  T.eq(sim:Press("regrowth"), nil)
  sim:Step(2)
  T.eq(up.hp, 600) T.eq(sim:Wait("up", "regrowth"), 21)
  T.eq(sim:Press("swift"), nil)
  T.eq(up.hp, 670)
  sim:Step(1.6)
  T.eq(sim:Press("swift"), "not ready yet")
  hurt()
  T.eq(sim:Press("chain"), nil)
  sim:Step(2.5)
  T.ok(up.hp >= 600 and right.hp == 550 and sim.players.down.hp == 525 and sim.players.left.hp == 500, "chain: " .. right.hp)
  T.eq(sim:Press("vigil"), nil)
  sim:Step(1.5)
  hurt()
  T.eq(sim:Press("shock"), nil)
  T.eq(up.hp, 750) T.eq(right.hp, 700)
  sim:Step(1.5)
  T.eq(sim:Press("shock"), nil, "the Vigil made it ready again")
  sim:Step(1.5)
  T.eq(sim:Press("shock"), "not ready yet")
  up.debuff = { kind = "poison", at = 999, till = 999 }
  T.eq(sim:Press("cleanse"), nil)
  sim:Step(1.5)
  T.eq(sim:Press("cleanse"), "no magic or poison to remove on up")
end)
