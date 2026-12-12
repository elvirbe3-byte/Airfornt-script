local player=game:GetService('Players').LocalPlayer
local S=require(player.PlayerScripts.AirfrontClient.Session)
local gameLib=game:GetService('ReplicatedStorage').Airfront.Game
local R=require(gameLib.RulesView)
local O=require(gameLib.Orders)
local session

for _,v in getgc(true) do
 if type(v)=='table' and getmetatable(v)==S and v.state then
  session=v
  break
 end
end

assert(session,'Session nuk u gjet')

local function decide(a,id)
 local me=a:owner(id)

 if not me or me.gone or me.left then
  return nil,'Spektator'
 end

 local share=250

 local r=R.new(
  function() return a end,
  function() return id end,
  function() return share end
 )

 if not me.placed then
  local land=a.terrain.landTiles

  for i=1,48 do
   local t=buffer.readu32(
    land,
    4*math.random(0,buffer.len(land)/4-1)
   )

   local p=r:primary(t)

   if p.ok and p.type=='spawn' then
    return r:primary_order(t,p),'Nisja'
   end
  end

  return nil,'Pres nisjen'
 end

 if not me.alive then
  return nil,'Jashtë loje'
 end

 local incoming,outgoing=0,0

 for _,v in a.shown.attacks do
  if not v.retreating then
   if v.target==id then
    incoming+=v.troops
   end

   if v.attacker==id then
    outgoing+=1
   end
  end
 end

 local danger=incoming>me.troops*0.18
 local home=a:anchor(id)

 if not home or home<=0 then
  return nil,'Pres hartën'
 end

 local w=a.map.W
 local spots={home}
 local edges={}

 for _,d in {1,-1,w,-w,w+1,w-1,1-w,-w-1} do
  local last=home

  for i=1,96 do
   local t=home+d*i

   if t<1 or t>=a.map.N then
    break
   end

   if a:tile_owner(t)~=id then
    table.insert(edges,t)
    break
   end

   last=t
  end

  table.insert(spots,last)
 end

 local keys=if danger then
  {'defense','city','factory','port'}
 elseif me.built[1]<=me.built[3] then
  {'city','factory','port','defense'}
 else
  {'factory','port','city','defense'}

 for _,key in keys do
  if me.gold>=r:cost(key) then
   for _,t in spots do
    local b=r:placement(key,t,1)

    if b.ok and b.price<=me.gold then
     return O.build(
      require(gameLib.Kinds).BUILDING[key],
      b.tile,
      1
     ),'Ndërtim: '..key
    end
   end
  end
 end

 if danger then
  return nil,'Mbrojtje'
 end

 if outgoing>0 or me.troops<math.max(100,me.cap*0.28) then
  return nil,'Grumbulloj trupa'
 end

 share=if me.troops>me.cap*0.8 then 350 else 200

 local best,score,label=nil,0,'Ruaj rezervat'

 local function consider(t)
  local p=r:primary(t)

  if not p.ok then
   return
  end

  local rank=0

  if p.type=='expand' then
   rank=10

  elseif p.type=='attack' or p.type=='boat' then
   local enemy=a:owner(p.target)

   if not enemy
    or not enemy.alive
    or p.target==id
    or a:friendly(id,p.target) then
    return
   end

   if enemy.troops>me.troops*0.72 then
    return
   end

   rank=(if p.type=='attack' then 4 else 1)
    +me.troops/(me.troops+enemy.troops)
  end

  if rank>score then
   best=r:primary_order(t,p)
   score=rank

   label=if p.type=='expand' then
    'Zgjerim'
   else
    'Sulm: '..a:name(p.target)
  end
 end

 for _,t in edges do
  consider(t)
 end

 for _,k in me.borders do
  local other=a:owner(k)

  if other and other.alive and other.anchor>0 then
   consider(other.anchor)
  end
 end

 return best,label
end

local gui=player.PlayerGui
local old=gui:FindFirstChild('ElvirStrategyAI')

if old then
 old:Destroy()
end

local screen=Instance.new('ScreenGui')
screen.Name='ElvirStrategyAI'
screen.ResetOnSpawn=false
screen.DisplayOrder=150

local function button(x,width,text)
 local b=Instance.new('TextButton')

 b.Position=UDim2.new(0,8+x,0.35,0)
 b.Size=UDim2.fromOffset(width,44)
 b.Text=text
 b.Font=Enum.Font.GothamMedium
 b.TextSize=12
 b.TextColor3=Color3.new(1,1,1)
 b.BackgroundColor3=Color3.fromRGB(26,35,46)

 Instance.new('UICorner',b)

 b.Parent=screen
 return b
end

local toggle=button(0,180,'ELVIR AI')
local close=button(184,40,'X')

local active=true
local elapsed=0
local beat

local function step()
 local a=session.state

 if session.mode==S.MODE_TITLE
  or not a
  or not a:ready()
  or a.local_owner<=0 then
  return 'Hyr në ndeshje'
 end

 if session.paused or a:ending() then
  return 'Në pritje'
 end

 local order,msg=decide(a,a.local_owner)

 if order and active
  and screen.Parent
  and a==session.state then

  assert(O.clean(order),'Urdhër i pavlefshëm')

  session:send_order(order)

  screen:SetAttribute(
   'Sent',
   (screen:GetAttribute('Sent') or 0)+1
  )

  screen:SetAttribute('Last',msg)
 end

 return msg
end

local function refresh()
 if not active then
  toggle.Text='AI OFF • NIS'
  return
 end

 local ok,msg=pcall(step)

 if not ok then
  active=false
  screen:SetAttribute('Error',tostring(msg))
  warn(msg)
  toggle.Text='Gabim • NIS'
  return
 end

 toggle.Text='NDAL • '..msg
end

toggle.Activated:Connect(function()
 active=not active
 elapsed=0
 refresh()
end)

close.Activated:Connect(function()
 screen:Destroy()
end)

screen.Destroying:Connect(function()
 active=false

 if beat then
  beat:Disconnect()
 end
end)

screen.Parent=gui

beat=game:GetService('RunService').Heartbeat:Connect(function(dt)
 if not screen.Parent then
  beat:Disconnect()
  return
 end

 elapsed+=dt

 if active and elapsed>=3 then
  elapsed=0
  refresh()
 end
end)

refresh()

local tests={}

if session.mode==S.MODE_TITLE and session.state:ready() then
 for id,o in session.state.shown.owners do
  if o.alive and o.placed then
   local order,label=decide(session.state,id)

   if order then
    assert(O.clean(order))
   end

   table.insert(tests,label)

   if #tests>=20 then
    break
   end
  end
 end
end

return toggle.Text,tests,beat.Connected
