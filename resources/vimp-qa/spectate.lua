-- Pure observer metrics. The inspector retains all camera authority.
QASpectate={}
local A=QASpectate
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<10000000 end
local function vec(v)return type(v)=='table' and finite(v.x) and finite(v.y) and finite(v.z) end
local function sub(a,b)return {x=a.x-b.x,y=a.y-b.y,z=a.z-b.z} end
local function length(v)return math.sqrt(v.x*v.x+v.y*v.y+v.z*v.z) end
function A.supports(id)return id=='I5' end
function A.new(generation)return {generation=generation,n=0,posError=0,travel=0,follow=0,stable=0,first=nil,previous=nil}end
function A.sample(s,t,v)
 if not finite(t) or t<0 or (s.previous and t<=s.previous.t) or v.generation~=s.generation
  or not vec(v.actor) or not vec(v.actual) or not vec(v.expected) or not finite(v.fov) then return false,'invalid' end
 local err=length(sub(v.actual,v.expected))
 s.posError=math.max(s.posError,err)
 if err>.35 or math.abs(v.fov-48)>.5 then return false,'mismatch' end
 local relative=sub(v.actual,v.actor);local expectedRelative=sub(v.expected,v.actor)
 if not s.first then s.first={actor=v.actor,actual=v.actual,offset=expectedRelative} end
 s.travel=math.max(s.travel,length(sub(v.actor,s.first.actor)))
 local p=s.previous
 if p and t-p.t<=200 then
  -- User orbit changes are allowed, but only a stable-orbit segment proves follow.
  if length(sub(expectedRelative,p.offset))<=.10 then
   local da=sub(v.actor,p.actor);local dc=sub(v.actual,p.actual)
   if length(sub(da,dc))<=.25 then s.stable=s.stable+1 end
  end
 end
 if s.first and length(sub(expectedRelative,s.first.offset))<=.10 then
  local da=sub(v.actor,s.first.actor);local dc=sub(v.actual,s.first.actual)
  if length(da)>=.5 and length(sub(da,dc))<=.35 then s.follow=s.follow+1 end
 end
 s.previous={t=t,actor=v.actor,actual=v.actual,offset=expectedRelative,relative=relative}
 s.n=s.n+1
 return true
end
function A.report(s,cleanup,reason)
 local metrics={{label='Render samples',value=s.n},{label='Peak camera pose error',value=math.floor(s.posError*1000)/1000,unit='m'},
 {label='Actor displacement',value=math.floor(s.travel*1000)/1000,unit='m'},{label='Camera follow samples',value=s.follow},
 {label='Own camera removed',value=cleanup and cleanup.removed==true and 'yes' or 'unverified'},
 {label='Gameplay camera rendering',value=cleanup and cleanup.gameplay==true and 'yes' or 'unverified'}}
 if not cleanup or cleanup.removed~=true or cleanup.gameplay~=true then
  return 'BLOCKED','Camera cleanup/restoration not confirmed; never force another renderer off.',metrics
 end
 if reason=='mismatch' then return 'FAIL','Bound camera pose/FOV readback mismatch. Own camera released.',metrics end
 if reason~='accepted' then return 'BLOCKED','Invalid or unavailable camera sample. Own camera released.',metrics end
 if s.n<50 or s.follow<3 or s.stable<10 then return 'INCONCLUSIVE','Camera readbacks captured; voluntary actor motion or stable-orbit evidence insufficient. Own camera released; no scope change.',metrics end
 return 'INCONCLUSIVE','Own rendered camera position/FOV followed consenting bound actor; gameplay camera restored. No aim/pixel/network scope certification.',metrics
end
