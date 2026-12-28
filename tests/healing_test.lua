-- Steamy Healz: the pure heal-size rules, and the addon run in a mock game.
T.test("heal sizes, limits and colour points agree", function()
  local R = T.load("SteamyHealz_Rules.lua").Rules
  assert(R.Amount("Heals a friendly target for 295 to 341.")==318)
  assert(R.Amount("Heal your target for 1,966 to 2,194.")==2080)
  assert(R.Amount("nothing")==nil)
  local s=R.Sizes{{id=1,amount=50},{id=2,amount=300},{id=3,amount=600},{id=4,amount=900}}
  assert(s.small.id==2 and s.medium.id==3 and s.big.id==4)
  assert(R.Sizes{{id=1,amount=50}}.small.id==1)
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
  local mana=900; local buffs={}; UnitPower=function() return fight and secret(mana) or mana end; UnitPowerMax=function() return 1000 end
  UnitIsConnected=function() return true end; UnitIsVisible=UnitIsConnected; UnitIsDeadOrGhost=function() return false end
  C_Spell={GetSpellCooldownDuration=function(i) return secret(i) end,GetSpellInfo=function() return {castTime=2000} end,GetSpellName=function(i) return S[i] and S[i][1] end,GetSpellDescription=function(i) return S[i][2] end,GetSpellPowerCost=function(i) return {{type=0,cost=S[i][3]}} end}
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
  C_UnitAuras={GetAuraDataBySpellName=function(u,n) assert(not fight); return buffs[u..n] end,GetUnitAuraBySpellID=function(_,id) if fight then return end; return id==139 and {expirationTime=clock+12,duration=12} or nil end,GetUnitAuraInstanceIDs=function() error"hidden in a fight" end}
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
  SteamyHealzDB=nil; GoingGracefulDB=old and {hold="F9",auto=true,best={easy=70},places={players={x=5,y=6,scale=1.2}},log={"old"}} or nil
  local ev; for _,f in ipairs(frames) do if f.scr.OnEvent then ev=f end end
  ev.scr.OnEvent(ev,"PLAYER_LOGIN")
  if class~="PRIEST" then assert(not icon and next(binds)==nil and not ev.scr.OnUpdate,"does nothing for others")
   SlashCmdList.STEAMYHEALZ(); assert(said:find"for priests"); return end
  local function run(s) for _=1,s*20 do clock=clock+.05; ev.scr.OnUpdate(ev,.05) end end
  if old then
    -- The addon under its old name is still on: wait, then take its settings along
    assert(SteamyHealzTakeover.shown and not icon and next(binds)==nil and not ev.scr.OnUpdate,"waits for the old addon")
    SteamyHealzTakeover:Hide(); SlashCmdList.STEAMYHEALZ(); assert(SteamyHealzTakeover.shown)
    GoingGracefulDB.hold="F8"; for _,f in ipairs(frames) do if f.kind=="Button" and f.text=="Turn off and reload" then f.scr.OnClick(f) end end
    assert(reloaded and not oldOn,"the old one is off")
    local db=SteamyHealzDB; assert(db.hold=="F8" and db.auto and db.best.easy==70 and db.places.players.x==5 and db.places~=GoingGracefulDB.places and #db.log==0)
    local again={}; for _,f in ipairs(T.files()) do T.load(f,again) end
    for _,f in ipairs(frames) do if f.scr.OnEvent then ev=f end end
    ev.scr.OnEvent(ev,"PLAYER_LOGIN"); run(1); assert(icon and binds.F8=="SteamyHealz_Hold" and db.started,"starts with the old Hold button")
    -- Turned on once more: our own settings stay
    db.hold="F7"; oldOn=true; again={}; for _,f in ipairs(T.files()) do T.load(f,again) end
    for _,f in ipairs(frames) do if f.scr.OnEvent then ev=f end end
    ev.scr.OnEvent(ev,"PLAYER_LOGIN"); assert(db.hold=="F7","copied only once"); return
  end
  local function setting(l) for _,i in ipairs(ns.Windows.Items()) do if i.label==l then return i end end end
  local function setHold(k) setting"Hold button".set(k); run(1) end
  local function click(t) for _,f in ipairs(frames) do if f.kind=="Button" and f.text==t then f.scr.OnClick(f) end end end
  local function hold(down) assert(binds[SteamyHealzDB.hold]=="SteamyHealz_Hold","hold key is bound")
   SteamyHealz_Hold:Snippet(SteamyHealz_Hold.attr._onclick,down); SteamyHealz_Hold.scr.OnClick(SteamyHealz_Hold,"LeftButton",down) end
  local function press(k) local b=_G[assert(layer[k],k)]; if b.scr.PreClick then b.scr.PreClick(b,"LeftButton",true) end
   if b.attr.type=="focus" then focus=b.attr.unit end; if b.scr.PostClick then b.scr.PostClick(b,"LeftButton",true) end
   if b.attr.type=="spell" then assert(b.attr.spell,"no spell on "..k); ev.scr.OnEvent(ev,"UNIT_SPELLCAST_SENT","player",UnitName(focus).." Surname","g",b.attr.spell); ev.scr.OnEvent(ev,"UNIT_SPELLCAST_SUCCEEDED","player","g",b.attr.spell) end end
  -- R5 arrives as a keyboard key; it is learned by pressing it
  run(1); assert(not next(layer) and not next(binds),"no hold button, no bindings")
  local function learn(...) setHold"ask"; local c
   for _,f in ipairs(frames) do if f.scr.OnKeyDown then c=f end end
   assert(c.shown); for _,k in ipairs{...} do c.scr.OnKeyDown(c,k) end; run(1); return c.shown end
  assert(SteamyHealzPractice.shown,"shows itself the first time")
  assert(learn("LSHIFT"),"a modifier is refused"); run(16)
  assert(not learn("PAD2") and not SteamyHealzDB.hold,"B cancels")
  assert(not learn("F10") and SteamyHealzDB.hold=="F10"); assert(binds.F10 and binds["CTRL-F10"]=="SteamyHealz_Hold")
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
  setHold"PADLSHOULDER"; hold(true); assert(layer.PADRSTICK=="SteamyHealz_Castshield" and layer.PADRSHOULDER=="SteamyHealz_Pickself"); hold(false)
  fight=true; setHold"PADRSTICK"; assert(binds.PADLSHOULDER,"never changes in a fight"); fight=false; run(1)
  assert(binds.PADRSTICK); learn"F10"
  -- Timers: Renew's rest and the shield wait, in a fight on our own clock
  run(20); local bx; for _,f in ipairs(frames) do if f.renew and f.shown and f.hint then bx=f end end
  assert(bx and bx.renew.text=="","nothing runs")
  local dim=ns.display.panel; local alpha; dim.SetAlpha=function(_,a) alpha=a end; run(.2); assert(alpha==0.4,"faded"); hold(true); run(.2); assert(alpha==1,"bright while held"); fight=true; press"PADRSHOULDER"; press"PAD4"; press"PADLSHOULDER"; run(1)
  assert(SteamyHealzDB.lasts.renew==12,"learned after the first fight")
  assert(bx.renew.text:find"^Y 1[12]$" and bx.shield.text:find"^L1 1[45]$",tostring(bx.renew.text)); assert(ns.display.heals.renew.label.text:find"^1[12] s$")
  ev.scr.OnEvent(ev,"SPELL_UPDATE_COOLDOWN"); run(16); assert(bx.renew.text=="" and ns.display.heals.renew.label.text=="Renew")
  fight=false; press"PAD4"; run(1); assert(bx.renew.text:find"^Y 1"); hold(false)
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
   assert(a.slots.magic.on and not a.slots.disease.on and not ns.display.heals.disease.shown and ns.display.heals.magic.shown,"only what you can remove")
   assert(b.markTexts.magic[2].text=="L3" and b.real.shown); hold(true); assert(layer.PADLSTICK=="SteamyHealz_Castmagic" and not layer.PADBACK,"View stays the game's")
   fight=true; press"PADDUP"; press"PADLSTICK"; hold(false); fight=false; run(1); assert(table.concat(ns.Lines(),"\n"):find("PASS|r  6 Dispels cast in fights: Dispel Magic (magic) 1",1,true))
   ids[#ids+1]=528; ev.scr.OnEvent(ev,"SPELLS_CHANGED"); run(1); assert(a.slots.disease.on and ns.display.heals.disease.shown); hold(true); assert(layer.PADBACK=="SteamyHealz_Castdisease"); hold(false)
   setHold"PADLSTICK"; assert(b.markTexts.magic[2].text=="R3"); hold(true); assert(layer.PADRSTICK=="SteamyHealz_Castmagic"); hold(false); learn"F10" end
  -- Max health hidden for a moment: the last known one counts
  do local was=UnitHealthMax; UnitHealthMax=function() return secret(1) end; ev.scr.OnEvent(ev,"GROUP_ROSTER_UPDATE"); run(1); UnitHealthMax=was
   assert(table.concat(ns.Lines(),"\n"):find"the last known one is used"); hp.party2=.75; run(.2); assert(ns.display.boxes.up.glyphs.medium.col[4]==0 and ns.display.boxes.up.glyphs.small.col[4]==1); hp.party2=.3; run(1) end
  -- Auto: off until asked for, and only in a dungeon group
  dungeon=true; run(1); assert(not layer.PADDUP,"off by default")
  setting"Auto in dungeons".set(true); run(1)
  assert(layer.PADDUP=="SteamyHealz_Pickup" and layer.PAD1=="SteamyHealz_Castsmall" and layer["SHIFT-PAD1"]=="GAME_PAD1")
  hold(true); assert(not layer.PADDUP and layer.PADFORWARD,"holding gives the normal buttons"); hold(false); assert(layer.PADDUP)
  core=false; run(1); assert(not layer.PADDUP,"an open window keeps the D-pad")
  ev.scr.OnEvent(ev,"PLAYER_REGEN_DISABLED"); fight=true
  assert(layer.PADDUP=="SteamyHealz_Pickup","ready as a fight starts"); run(1)
  fight=false; core=true; run(1); assert(layer.PADDUP); hold(true); dungeon=false; run(1)
  assert(binds.F10,"the hold key stays bound while it is down"); hold(false)
  assert(not layer.PADDUP,"leaving the dungeon goes back to holding"); hold(true); assert(layer.PADDUP); hold(false)
  -- Practice: own buttons, no real spell, a score, and a real fight ends it
  local realFocus=focus; local speed=0; GetUnitSpeed=function() return speed end
  local function sim(k) local b=_G[assert(layer[k],k)]; assert(b.name:find"^SteamyHealz_Sim" and not b.attr.type,k.." casts nothing real"); b.scr.OnClick(b) end
  local function shows(x) for _,f in ipairs(frames) do if f.shown and type(f.text)=="string" and f.text:find(x,1,true) then return true end end end
  setting"Auto in dungeons".set(false); run(1)
  -- Moving the display: D-pad, L1/R1, A; a fight cancels it
  SteamyHealzDB.places={}; ns.Windows.ShowSettings(); setting"Place and size".run()
  assert(not opened() and shows"D-pad: move" and shows"100%" and shows"Reset")
  local function key(k,t) run(t or .4); local b=_G[assert(binds[k],k)]; assert(b.name:find"^SteamyHealz_Move",k); b.scr.OnClick(b,"LeftButton",true); if binds[k] then b.scr.OnClick(b,"LeftButton",false) end end
  key("PAD1",0); assert(not opened(),"the A that pressed Move doesn't save"); run(1)
  assert(far"left" and not far"up","the made-up group shows one too far"); assert(ns.display.boxes.down.madeUp.magic.shown and not ns.display.boxes.down.real.shown)
  local mv; for _,f in ipairs(frames) do if f.grips then mv=f end end; local function at(n) return SteamyHealzDB.places[n] end
  binds={}; mv.scr.OnUpdate(mv); assert(binds.PADDUP,"taken back when the game's bindings return")
  SteamyHealz_MoveRIGHT.scr.OnClick(nil,nil,true); clock=clock+.4; for _=1,5 do clock=clock+.031; mv.scr.OnUpdate(mv) end
  SteamyHealz_MoveRIGHT.scr.OnClick(nil,nil,false); local x1=mv.places.players.x; clock=clock+1; mv.scr.OnUpdate(mv); assert(x1==60 and mv.places.players.x==x1,"held keeps moving, let go stops: "..x1)
  key"PADDUP"; key"PADRSHOULDER"; assert(shows"105%" and not mv.places.heals,"the heals follow the players"); key"PAD4"; key"PADDDOWN"; click"+"; click"+"; click"Save"
  assert(opened() and at"players".x==60 and at"players".y==10 and math.abs(at"players".scale-1.05)<.001,"players moved and bigger")
  assert(at"heals".y==-10 and math.abs(at"heals".scale-at"players".scale)>.001,"heals on their own"); run(1); assert(not binds.PADDUP and binds.F10,"the pad is the game's again")
  local was=SteamyHealzDB.places; setting"Place and size".run(); key"PADDUP"; key"PAD2"; assert(SteamyHealzDB.places==was and at"players".y==10,"B keeps the old place")
  setting"Place and size".run(); mv.grips.heals.scr.OnMouseDown(); mv.grips.heals.scr.OnDragStart(); mv.grips.heals.scr.OnDragStop(); click"Cancel"; assert(SteamyHealzDB.places==was)
  setting"Place and size".run(); key"PAD4"; key"PAD3"; key"PAD1"; assert(at"players" and not at"heals","X puts the heals back beside the players"); was=SteamyHealzDB.places
  ns.Windows.HideSettings(); setting"Place and size".run(); ev.scr.OnEvent(ev,"PLAYER_REGEN_DISABLED"); assert(not opened() and not binds.PADDUP and SteamyHealzDB.places==was,"a fight cancels it"); run(1)
  hold(true); assert(layer.PADDUP=="SteamyHealz_Pickup","real buttons after moving"); hold(false)
  setting"Practice".run(); assert(SteamyHealzPractice.shown and shows"No run yet")
  click"Easy"; assert(not SteamyHealzPractice.shown,"the window makes way"); run(9)
  assert(shows"Hold F10 and press"); hold(true); run(1); assert(shows"Keep holding")
  sim"PADDUP"; sim"PAD1"; run(1); assert(shows"PRACTICE" and shows"no heal needed yet","a press is judged at once")
  run(2); assert(shows"R1" and shows"Brakka" and ns.display.boxes.up.classFile=="WARRIOR" and shows"Medium","the buttons are explained")
  local lit; for _=1,200 do if lit then break end run(.1); for _,k in ipairs{"small","medium","big"} do lit=lit or ns.display.heals[k].lit.col[4]==1 end end
  assert(lit,"the needed heal lights up in the list")
  sim"PAD4"; run(2); assert(shows"Y 1","Renew counts down in practice"); sim"PAD4"; run(.2); assert(shows"Renew still had"); assert(focus==realFocus,"focus untouched"); run(90)
  assert(SteamyHealzPractice.shown and shows"Last run: Easy" and shows"Right heal","score after the run"); assert(SteamyHealzDB.last.presses==1 and not SteamyHealzDB.best.easy,"one press is no best score"); hold(false); assert(not layer.PADDUP)
  click"Easy"; run(62); assert(SteamyHealzPractice.shown,"never stuck in practice")
  click"Hard"; run(1); ev.scr.OnEvent(ev,"PLAYER_REGEN_DISABLED"); fight=true
  hold(true); assert(layer.PADDUP=="SteamyHealz_Pickup" and not SteamyHealzPractice.shown,"a real fight brings the real buttons"); hold(false); run(1); fight=false; run(1)
  ev.scr.OnEvent(ev,"PLAYER_REGEN_ENABLED"); assert(table.concat(SteamyHealzDB.log,"\n"):find("PASS  4 Heals",1,true),"results are logged")
  -- The Settings window's own buttons
  SteamyHealzPractice:Hide(); ns.Windows.ShowSettings(); assert(shows"Hold button" and shows"Automatic" and shows"Tanky")
  click"R3"; run(1); assert(SteamyHealzDB.hold=="PADRSTICK" and binds.PADRSTICK); click"Tanky"; run(1); assert(SteamyHealzDB.tank=="Tanky" and ns.display.boxes.up.auras.unit=="party1")
  do local n=0; local lib=LibStub; LibStub=function(x) local l=lib(x); l.Hide=function() n=n-1 end; l.Show=function() n=n+1 end; return l end
   setting"Minimap icon".set(false); assert(n==-1 and SteamyHealzDB.minimap.hide and not setting"Minimap icon".get()); setting"Minimap icon".set(true); assert(n==0 and not SteamyHealzDB.minimap.hide) end
  -- The report: plain text, and nobody's name in it
  click"Copy report"; assert(not opened() and SteamyHealzReport.shown)
  local text=SteamyHealzReport.edit.text; assert(text:find("Steamy Healz 9.9, game 1.60.1",1,true) and text:find("PASS  4 Heals",1,true) and text:find("login on",1,true),text)
  assert(not text:find("|",1,true) and not text:find"Tanky" and not text:find"party%d",text)
  local e=SteamyHealzReport.edit; e:SetText"typed"; e.scr.OnTextChanged(e,true); assert(e.text==text,"can't be changed"); click"Close"; assert(not SteamyHealzReport.shown)
end

for _, class in ipairs({ "PRIEST", "MAGE", "OLD" }) do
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
    spells = { small = { amount = 320, cost = 155, cast = 2.5 }, medium = { amount = 760, cost = 305, cast = 2.5 },
      big = { amount = 1300, cost = 455, cast = 2.5 }, renew = { amount = 500, cost = 170, cast = 0 }, shield = { amount = 400, cost = 200, cast = 0 },
      magic = { cost = 100, cast = 0 }, disease = { cost = 60, cast = 0 } } })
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
  local s = { amount = 300, cost = 10, cast = 2 }
  local sim = ns.Sim.New({ level = "easy", random = function() return 0 end, players = { { slot = "up", name = "Tank", max = 3000, tank = true } },
    spells = { small = s, medium = s, big = s, magic = { cost = 10, cast = 0 } } })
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
  T.eq(ns.Rules.Ready({ fortitude = {}, mana = 0.6 }), nil)
  T.eq(ns.Rules.Ready({ fortitude = { "Rogue", "you" }, innerFire = true, mana = 0.42 }), "Fortitude: Rogue, you  \194\183  Inner Fire  \194\183  Drink (42% mana)")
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
