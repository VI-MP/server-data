-- Synthetic native boundary: generated solid-color JPEG fixture, no game capture.
local TEST_JPEG='data:image/jpeg;base64,/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAAEAAgDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDxGiiitjI//9k='
dofile('resources/vimp-qa-inspector/media_qa.lua')
local count=0;local function check(cond,label) assert(cond,label);count=count+1 end
local function setup()
 local e={};local tasks={};local events={};local ctx={mode='local-visual',authorized=true,token=7,rev=10};local t=0
 local state={shots=0,live=true,allowed=true,events=events,frame=0,report=nil}
 ctx.env=e;ctx.current=function()return state.live end
 ctx.report=function(phase,status,message,metrics) state.report={phase=phase,status=status,message=message,metrics=metrics} end
 e.GetGameTimer=function()return t end;e.GetFrameCount=function()return state.frame end;e.GetFrameTime=function()return .016 end
 e.Wait=function(ms)t=t+math.max(ms,16);state.frame=state.frame+1;if state.revokeOnWait then state.allowed=false end;coroutine.yield()end
 e.CreateThread=function(fn) tasks[#tasks+1]=coroutine.create(fn) end
 e.SendNUIMessage=function(m)events[#events+1]=m end
 e.TakeVimpScreenshot=function(opts,cb)check(opts.width==320 and opts.quality==.75,'bounded game-only request');state.shots=state.shots+1;state.callback=cb;if not state.defer then cb(TEST_JPEG,nil)end;return 1 end
 local function tick(n)for _=1,n or 1 do for _,co in ipairs(tasks)do if coroutine.status(co)~='dead'then local ok,why=coroutine.resume(co);assert(ok,why)end end end end
 return ctx,state,tick
end
local capture='QA.CLIENT.CAPTURE.NATIVE';local overhead='QA.CLIENT.CAPTURE.OVERHEAD'
-- Explicit consent for this scope permits actual native request without prompt.
local c,s,tick=setup();c.suiteCaptureAllowed=function()return s.allowed end
check(QAMedia.run(capture,c),'automatic capture started');tick();check(s.shots==1 and #s.events==0,'no extra prompt');check(s.report.status=='INCONCLUSIVE','metadata does not certify visual');check(s.report.metrics[1].value==8,'JPEG width readback');check(not s.report.message:find('data:image/',1,true),'bytes not exposed')
-- Denied/expired consent fails closed and does not even display a prompt.
c,s,tick=setup();s.allowed=false;c.suiteCaptureAllowed=function()return s.allowed end
check(QAMedia.run(capture,c),'blocked run starts');tick();check(s.shots==0 and #s.events==0 and s.report.status=='BLOCKED','denied native request')
-- Revocation during frame sampling prevents the overhead image request.
c,s,tick=setup();s.revokeOnWait=true;c.suiteCaptureAllowed=function()return s.allowed end
check(QAMedia.run(overhead,c),'overhead starts');tick(10);check(s.shots==0 and s.report.status=='BLOCKED','revoked before native call')
-- Revocation while waiting for callback discards the late payload.
c,s,tick=setup();s.defer=true;c.suiteCaptureAllowed=function()return s.allowed end
check(QAMedia.run(capture,c),'deferred capture starts');tick();check(s.shots==1,'request issued');s.allowed=false;s.callback(TEST_JPEG,nil);tick(2);check(s.report.status=='BLOCKED' and #s.report.metrics==0,'late capture no evidence after revoke')
-- Single case still waits for its own affirmative message.
c,s,tick=setup();check(QAMedia.run(capture,c),'single case starts');tick();check(s.shots==0 and #s.events==1,'per-case prompt');local p=s.events[1];check(not QAMedia.ack({token=7,rev=10,caseId=capture,nonce=p.nonce,action='confirm_game_capture',accept=false}),'decline no capture');check(QAMedia.ack({token=7,rev=10,caseId=capture,nonce=p.nonce,action='confirm_game_capture',accept=true}),'explicit single case consent');tick(2);check(s.shots==1 and s.report.status=='INCONCLUSIVE','single case readback')
-- Sound, desktop, screenshots and serialized URI never enter the NUI event payload.
local function contains(v)if type(v)=='string'then return v:find('data:image/',1,true)~=nil elseif type(v)=='table'then for _,x in pairs(v)do if contains(x)then return true end end end;return false end
check(not contains(s.events) and not contains(s.report),'no image payload retained');print('suite capture consent: '..count..' PASS; native boundary mocked')
-- Photo is an actual camera/native metadata route (native boundary mocked).
do
 local before=count;local id='QA.EXT.VISE.CAMERA.PHOTO'
 local function photoSetup(opts)
  opts=opts or {}
  local c,s,tick=setup();local e=c.env
  s.camera=false;s.renderer=false;s.foreign=opts.foreignInitially==true;s.fovs={};s.creates=0;s.destroyed=0;s.unrenders=0
  e.PlayerPedId=function()return 7 end;e.DoesEntityExist=function(h)return h==7 end
  e.IsEntityAPed=e.DoesEntityExist;e.IsPedAPlayer=e.DoesEntityExist
  e.GetEntityCoords=function(h)assert(h==7);return {x=s.shift or 0,y=0,z=10}end
  e.vector3=function(x,y,z)return {x=x,y=y,z=z}end;e.GetHashKey=function(n)assert(n=='DEFAULT_SCRIPTED_CAMERA');return 4 end
  e.CreateCamera=function(hash,flag)assert(hash==4 and flag==false);s.camera=true;s.creates=s.creates+1;return 51 end
  e.DoesCamExist=function(h)return h==51 and s.camera end
  e.SetCamCoord=function(h,v,flag)assert(h==51 and s.camera and flag==false);s.coords=v end
  e.GetCamCoord=function(h)assert(h==51);return s.coords end
  e.GetFinalRenderedCamCoord=function()return opts.wrongFinal and {x=99,y=0,z=0} or s.coords end
  e.PointCamAtCoord=function(h,p)assert(h==51 and p.z==10.85)end
  e.SetCamFov=function(h,f)assert(h==51 and s.camera);s.fovs[#s.fovs+1]=f;if f~=60 or not opts.badSecond then s.fov=f end end
  e.GetCamFov=function(h)assert(h==51);return s.fov end
  e.SetCamActive=function(h,v)assert(h==51);s.active=v end
  e.IsCamActive=function(h)return h==51 and s.active end
  e.IsCamRendering=function(h)return h==51 and s.renderer and not s.foreign end
  e.IsGameplayCamRendering=function()return not s.renderer and not s.foreign end
  e.RenderScriptCams=function(v)assert(not s.foreign,'never turn foreign view off');s.renderer=v;if not v then s.unrenders=s.unrenders+1 end end
  e.DestroyCam=function(h,v)assert(h==51 and v==false);s.camera=false;s.destroyed=s.destroyed+1 end
  local capture=e.TakeVimpScreenshot
  e.TakeVimpScreenshot=function(options,cb)
   local ret=capture(options,cb)
   if opts.foreignAfterFirst and s.shots==1 then s.foreign=true end
   if opts.revokeAfterFirst and s.shots==1 then s.allowed=false end
   if opts.driftAfterFirst and s.shots==1 then s.shift=.4 end
   return ret
  end
  if not opts.manual then c.suiteCaptureAllowed=function()return s.allowed end end
  return c,s,tick
 end
 local c,s,tick=photoSetup();check(QAMedia.run(id,c),'photo starts automatically');tick(5)
 check(s.report and s.report.status=='INCONCLUSIVE','camera/metadata partial only')
 check(s.shots==2 and s.fovs[1]==44 and s.fovs[2]==60,'two distinct FOV metadata requests')
 check(s.creates==1 and s.destroyed==1 and s.unrenders==1 and not s.camera,'own camera removed')
 check(#s.report.metrics==8 and s.report.metrics[8].label=='gameplayRestored' and s.report.metrics[8].value=='true','restoration measured')
 check(not contains(s.report) and not contains(s.events),'no image URI escaped')
 c,s,tick=photoSetup();s.allowed=false;check(QAMedia.run(id,c),'denied photo scoped');tick()
 check(s.report.status=='BLOCKED' and s.creates==0 and s.shots==0,'no camera and no screenshot without consent')
 c,s,tick=photoSetup({manual=true});check(QAMedia.run(id,c),'manual photo scoped');tick()
 check(s.shots==0 and s.creates==0 and s.events[1].probe=='photo','two-shot specific prompt before camera')
 local p=s.events[1]
 check(QAMedia.ack({token=7,rev=10,caseId=id,nonce=p.nonce,action='confirm_game_capture',accept=true}),'manual consent')
 tick(5);check(s.shots==2 and s.report.status=='INCONCLUSIVE','manual two-shot consent works')
 for _,opt in ipairs({'badSecond','foreignInitially','foreignAfterFirst','revokeAfterFirst','driftAfterFirst','wrongFinal'})do
  c,s,tick=photoSetup({[opt]=true});check(QAMedia.run(id,c),'failure route started '..opt);tick(80)
  check(s.report and s.report.status=='BLOCKED','no false photo result '..opt)
  check(s.shots<2,'no second capture after invalid state '..opt)
  check(s.creates==s.destroyed and not s.camera,'cleanup of own camera '..opt)
  if opt=='foreignInitially' or opt=='foreignAfterFirst' then check(s.unrenders==0,'foreign global render untouched')end
 end
 print(('Photo camera metadata: %d PASS (native boundary mocked)'):format(count-before))
end
