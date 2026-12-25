dofile('resources/vimp-qa-inspector/media_qa.lua')
local LOCALE,ROLE='QA.EXT.TRAINER.UI.LOCALE','QA.EXT.TRAINER.UI.ROLE'
local n=0
local function check(v,m)assert(v,m);n=n+1 end
local function run(id,mode,roleOnly,details)
 local t,report,msg,acked,close=0,nil,nil,nil,0
 local env={CreateThread=function(f)f()end,Wait=function(ms)t=t+ms end,GetGameTimer=function()return t end}
 env.SendNUIMessage=function(d)
  if d.type=='qa:media-close'then close=close+1;return true end
  msg=d;local a={action='observe',token=d.token,rev=d.rev,nonce=d.nonce,caseId=d.caseId}
  for k,v in pairs(details)do a[k]=v end
  local stale={};for k,v in pairs(a)do stale[k]=v end;stale.nonce=a.nonce-1
  check(not QAMedia.ack(stale),'stale nonce rejected')
  acked=QAMedia.ack(a);if acked then check(not QAMedia.ack(a),'duplicate ack rejected')end
  return true
 end
 local ok=QAMedia.run(id,{mode=mode,roleOnly=roleOnly,authorized=true,token=1,rev=1,current=function()return true end,env=env,report=function(stage,status,reason,metrics)report={stage,status,reason,metrics}end})
 return ok,report,acked,close,msg
end
local function test(id,mode,role,details,expected)
 local ok,r,a,close,msg=run(id,mode,role,details)
 check(ok,'route started');check(msg and msg.probe==(id==ROLE and 'role' or 'locale'),'exact scoped probe')
 check(r and r[1]=='READBACK' and r[2]==expected,'terminal status '..expected);check(close==1,'single cleanup')
 check(a==(expected=='INCONCLUSIVE'),'typed acknowledgement result')
end
local locale={english=true,spanish=true,stableIds=true,layout=true,restored=true}
test(LOCALE,'local-visual',false,locale,'INCONCLUSIVE')
locale.stableIds=false;test(LOCALE,'local-visual',false,locale,'BLOCKED')
test(ROLE,'local-visual',false,{profile='local-visual',controlsMatch=true,stable=true,denied=false},'INCONCLUSIVE')
test(ROLE,'remote-visual',true,{profile='remote-visual',controlsMatch=true,stable=true,denied=true},'INCONCLUSIVE')
test(ROLE,'remote-visual',true,{profile='remote-visual',controlsMatch=true,stable=true,denied=false},'BLOCKED')
test(ROLE,'remote-visual',true,{profile='local-visual',controlsMatch=true,stable=true,denied=true},'BLOCKED')
check(not run(ROLE,'remote-visual',false,{}),'remote role requires explicit role-only context')
check(not run(LOCALE,'remote-visual',true,{}),'remote locale rejected')
check(not run(ROLE,'public-observer',true,{}),'public role rejected')
print('Locale and role media probe typed boundary: '..n..' PASS (DOM/NUI boundary mocked)')
