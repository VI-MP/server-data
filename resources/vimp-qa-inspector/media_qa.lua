-- Private inspector UI/media QA. Capture requires explicit per-case consent or fresh consent for this private automatic run. No data URI retained or transmitted.
QAMedia={}
local A=QAMedia
local routes={['QA.CLIENT.NUI.READY']='ready',['QA.CLIENT.OVERLAY']='overlay',['QA.CLIENT.NUI.DUI']='dui',
 ['QA.CLIENT.INPUT']='input',['QA.CLIENT.CAPTURE.NATIVE']='capture',['QA.CLIENT.CAPTURE.OVERHEAD']='overhead',['QA.EXT.VISE.CAMERA.PHOTO']='photo',
 ['QA.EXT.VISE.UI.PHONE-LANG']='phone',['QA.EXT.TRAINER.UI.LOCALE']='locale',['QA.EXT.TRAINER.UI.ROLE']='role'}
function A.supports(id)return routes[id]~=nil end
local active,seq=nil,0
local function finite(v,a,b)return type(v)=='number' and v==v and v>=a and v<=b end
local function integer(v,a,b)return finite(v,a,b) and v%1==0 end
local function current(c)
 if type(c)~='table' or (c.mode~='local-visual' and not(c.mode=='remote-visual' and c.roleOnly==true)) or c.authorized~=true or not integer(c.token,1,0x7fffffff) or not integer(c.rev,1,0x7fffffff) or type(c.current)~='function' then return false end
 local ok,v=pcall(c.current);return ok and v==true
end
local function call(e,n,...)
 if type(e[n])~='function' then error('Missing verified API '..n,0)end;return e[n](...)
end
local function need(e,names)for _,n in ipairs(names)do if type(e[n])~='function' then error('Missing verified API '..n,0)end end end
local function ensure(v,msg)if not v then error(msg,0)end;return v end
local function now(e)local v=call(e,'GetGameTimer');ensure(integer(v,-0x80000000,0xffffffff),'Timer unavailable');return v end
local function elapsed(e,t)return (now(e)-t)&0xffffffff end
local function still(s)return active==s and current(s.c)end
local function waitFor(s,ms,step,fn)
 local t=now(s.e)
 for _=1,math.ceil(ms/step)+2 do
  if not still(s) then return false end
  if fn() then return true end
  if elapsed(s.e,t)>=ms then return false end
  call(s.e,'Wait',step)
 end
 return false
end
local function add(m,key,v,unit)
 if type(v)=='boolean' then v=tostring(v)end
 if type(v)=='number' and not finite(v,-1e9,1e9) then return end
 if type(v)=='number' or type(v)=='string' then m[#m+1]={label=key,value=v,unit=unit or ''}end
end
local function send(s,typ)
 local ok,v=pcall(call,s.e,'SendNUIMessage',{type=typ,token=s.c.token,rev=s.c.rev,caseId=s.id,nonce=s.nonce,probe=s.route});return ok and v~=false
end
local function cleanup(s)
 if s.cleaned then return s.clean end;s.cleaned=true;local clean=true
 if s.dui then
  local h=s.dui;s.dui=nil
  local ok,result=pcall(call,s.e,'DestroyDui',h)
  local checked,available=pcall(call,s.e,'IsDuiAvailable',h)
  clean=ok and result~=false and checked and available==false
 end
 if s.cameraRelease then local ok,result=pcall(s.cameraRelease);if not ok or result~=true then clean=false end;s.cameraRelease=nil end
 if s.sent then send(s,'qa:media-close')end;s.clean=clean;return clean
end
function A.cancel()local s=active;active=nil;if s then cleanup(s)end end
function A.ack(d)
 local s=active
 if not s or not still(s) or type(d)~='table' or d.token~=s.c.token or d.rev~=s.c.rev or d.caseId~=s.id or d.nonce~=s.nonce or s.ack~=nil then return false,'Stale or invalid media-probe acknowledgement' end
 -- Only bounded typed evidence; arbitrary DOM/form/keyboard data cannot enter the result.
 local route=s.route;local a={}
 if route=='capture' or route=='overhead' or route=='photo' then
  if d.action~='confirm_game_capture' or d.accept~=true then return false,'Explicit game capture confirmation required' end;a.confirmed=true
 elseif route=='ready' then
  if d.action~='observe' or d.ready~=true then return false,'Page readiness unavailable' end;a.ready=true
 elseif route=='overlay' then
  if d.action~='observe' or not finite(d.alpha,0,1) or d.visible~=true or not finite(d.width,16,640) or not finite(d.height,12,260) then return false,'Overlay readback invalid' end
  a.alpha=d.alpha;a.visible=true;a.width=d.width;a.height=d.height
 elseif route=='input' then
  if d.action~='voluntary_button' or d.clickCount~=1 then return false,'One voluntary QA button action required' end;a.clickCount=1
 elseif route=='dui' then
  if d.action~='dui_observe' or d.step~=s.duiAwait or d.observed~=true then return false,'Unexpected DUI stage or missing DOM evidence' end
  a.observed=true;a.step=d.step
 elseif route=='phone' then
  if d.action~='observe' or d.languageChanged~=true or d.layoutChanged~=true or d.navigationRestored~=true then return false,'Synthetic phone readback invalid' end
  a.languageChanged=true;a.layoutChanged=true;a.navigationRestored=true
 elseif route=='locale' then
  if s.c.mode~='local-visual' or d.action~='observe' or d.english~=true or d.spanish~=true or d.stableIds~=true or d.layout~=true or d.restored~=true then return false,'Real Inspector locale readback invalid' end
  a.english=true;a.spanish=true;a.stableIds=true;a.layout=true;a.restored=true
 elseif route=='role' then
  if d.action~='observe' or d.profile~=s.c.mode or d.controlsMatch~=true or d.stable~=true or type(d.denied)~='boolean' or (s.c.mode=='remote-visual' and d.denied~=true) then return false,'Actual private role readback or negative callback invalid' end
  a.profile=d.profile;a.controlsMatch=true;a.stable=true;a.denied=d.denied
 else return false,'No page acknowledgement for this route' end
 s.ack=a;return true
end
-- Bounded JPEG header verification, no image body retained. Validate actual native payload size and dimensions from SOF.
local b64={};do local chars='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/' for i=1,#chars do b64[chars:sub(i,i)]=i-1 end end
local function jpegMetadata(data)
 local prefix='data:image/jpeg;base64,'
 if type(data)~='string' or #data<=#prefix or #data>524288 or data:sub(1,#prefix)~=prefix then return nil end
 local body=data:sub(#prefix+1);if #body%4~=0 or not body:match('^[A-Za-z0-9+/]+=?=?$') then return nil end
 -- Verify the expected JPEG end marker using at most the final two base64 quartets (no full decode).
 local tail={};for i=math.max(1,#body-7),#body,4 do
  local a,b,c,d=b64[body:sub(i,i)],b64[body:sub(i+1,i+1)],b64[body:sub(i+2,i+2)],b64[body:sub(i+3,i+3)]
  if a==nil or b==nil then return nil end;tail[#tail+1]=(a<<2)|(b>>4)
  if c then tail[#tail+1]=((b&15)<<4)|(c>>2);if d then tail[#tail+1]=((c&3)<<6)|d end end
 end
 if tail[#tail-1]~=255 or tail[#tail]~=217 then return nil end
 -- Only read first 16 KiB of encoded data; oversized metadata is an explicit unverified result.
 local bytes={}
 for i=1,math.min(#body,16384),4 do
  local a,b,c,d=b64[body:sub(i,i)],b64[body:sub(i+1,i+1)],b64[body:sub(i+2,i+2)],b64[body:sub(i+3,i+3)]
  if a==nil or b==nil then return nil end;bytes[#bytes+1]=(a<<2)|(b>>4)
  if c then bytes[#bytes+1]=((b&15)<<4)|(c>>2);if d then bytes[#bytes+1]=((c&3)<<6)|d end end
 end
 if bytes[1]~=255 or bytes[2]~=216 then return nil end
 local p=3
 while p+3<=#bytes do
  if bytes[p]~=255 then return nil end
  repeat p=p+1 until bytes[p]~=255 or p>#bytes
  local marker=bytes[p];p=p+1;if not marker or marker==218 or marker==217 then return nil end
  if marker==1 or (marker>=208 and marker<=215) then -- standalone marker
  else
   if not bytes[p+1] then return nil end;local len=bytes[p]*256+bytes[p+1]
   if len<2 or p+len-1>#bytes then return nil end
   if marker==192 or marker==193 or marker==194 then
    if len<8 then return nil end;local h=bytes[p+3]*256+bytes[p+4];local w=bytes[p+5]*256+bytes[p+6]
    if not integer(w,1,320) or not integer(h,1,3840) then return nil end
    return {width=w,height=h,encodedBytes=#body}
   end
   p=p+len
  end
 end
end
A.jpegMetadata=jpegMetadata -- pure testable header parser; no screenshot generation, storage or transmission.
local function frameSamples(s)
 local frames={};local first=call(s.e,'GetFrameCount');ensure(integer(first,0,0x7fffffff),'Frame counter unavailable')
 for _=1,5 do
  ensure(still(s),'Case cancelled');local dt=call(s.e,'GetFrameTime');ensure(finite(dt,0,10),'Frame time unavailable');frames[#frames+1]=dt*1000;call(s.e,'Wait',0)
 end
 local last=call(s.e,'GetFrameCount');ensure(integer(last,0,0x7fffffff) and last>first,'No advancing frame evidence')
 table.sort(frames);return frames[3],frames[#frames],last-first
end
local function capturePermission(s)
 local automatic=type(s.c.suiteCaptureAllowed)=='function'
 local function permitted()
  if not still(s) then return false end
  if automatic then local ok,allowed=pcall(s.c.suiteCaptureAllowed);return ok and allowed==true end
  return s.ack~=nil and s.ack.confirmed==true
 end
 if automatic then ensure(permitted(),'Suite game-only capture consent expired; no capture requested')
 else
  s.sent=true;ensure(send(s,'qa:media-probe'),'Could not show explicit game capture prompt')
  ensure(waitFor(s,15000,50,permitted),'No explicit game-only capture confirmation; no capture requested')
 end
 return permitted
end
local function captureMetadata(s,permitted,stable)
 local e=s.e
 local function allowed()
  if not permitted() then return false end
  if not stable then return true end
  local ok,v=pcall(stable);return ok and v==true
 end
 ensure(allowed(),'Case, consent or camera invalid before capture')
 local t=now(e);local done=false;local meta
 local id=call(e,'TakeVimpScreenshot',{width=320,quality=.75},function(data,err)
  -- A late/duplicate callback discards bytes without examining them; no logs or persistence.
  if done or not allowed()then return end;done=true
  if err==nil and data then local ok,v=pcall(jpegMetadata,data);if ok then meta=v end end
 end)
 ensure(integer(id,1,0xffffffff),'Screenshot request rejected')
 ensure(waitFor(s,10000,50,function()return done or not allowed() end) and done and allowed(),'Screenshot callback timeout, consent or camera expired; late image discarded')
 ensure(meta,'Invalid/unsupported JPEG metadata or screenshot failure')
 return meta,elapsed(e,t)
end
local function screenshot(s,m)
 local e=s.e;need(e,{'TakeVimpScreenshot','GetGameTimer','Wait'})
 if s.route=='overhead'then need(e,{'GetFrameCount','GetFrameTime'}) end
 local permitted=capturePermission(s)
 local pre,preMax,preFrames;if s.route=='overhead' then pre,preMax,preFrames=frameSamples(s)end
 local meta,latency=captureMetadata(s,permitted)
 add(m,'jpegWidth',meta.width,'px');add(m,'jpegHeight',meta.height,'px');add(m,'encodedBytes',meta.encodedBytes,'B');add(m,'requestLatency',latency,'ms')
 if s.route=='overhead'then local post,postMax,postFrames=frameSamples(s);add(m,'preFrameMedian',pre,'ms');add(m,'postFrameMedian',post,'ms');add(m,'frameMedianDelta',post-pre,'ms');add(m,'sampleFrames',preFrames+postFrames,'frames')end
 return 'Game back-buffer capture returned validated JPEG metadata; image discarded. No NUI/desktop/audio, persistence, upload or visual sync certification.'
end
-- Actual camera + game-only metadata witness at two independently read FOVs.
-- No guessed SetCamRot ABI, no global HUD/light changes; caller explicitly
-- authorizes both captures before either the camera or screenshot is requested.
local function photo(s,m)
 local e=s.e
 need(e,{'TakeVimpScreenshot','PlayerPedId','DoesEntityExist','IsEntityAPed','IsPedAPlayer','GetEntityCoords','vector3',
  'GetHashKey','CreateCamera','DoesCamExist','GetCamCoord','GetFinalRenderedCamCoord','GetCamFov','SetCamCoord','PointCamAtCoord','SetCamFov',
  'SetCamActive','IsCamActive','IsCamRendering','IsGameplayCamRendering','RenderScriptCams','DestroyCam'})
 local permitted=capturePermission(s)
 ensure(permitted() and call(e,'IsGameplayCamRendering')==true,'Gameplay camera unavailable; no foreign view disturbed')
 local p=call(e,'PlayerPedId')
 ensure(integer(p,1,0x7fffffff) and call(e,'DoesEntityExist',p)==true and call(e,'IsEntityAPed',p)==true and call(e,'IsPedAPlayer',p)==true,'Own player unavailable')
 local function vec(q)return q and finite(q.x,-1e5,1e5) and finite(q.y,-1e5,1e5) and finite(q.z,-1e5,1e5)end
 local origin=call(e,'GetEntityCoords',p,false);ensure(vec(origin),'Own player coordinates unavailable')
 local x,y,z=origin.x+2.5,origin.y+1.5,origin.z+1.6
 local function near(q,a,b,c,tol)return vec(q) and math.abs(q.x-a)<=tol and math.abs(q.y-b)<=tol and math.abs(q.z-c)<=tol end
 local function stationary()
  return permitted() and call(e,'PlayerPedId')==p and call(e,'DoesEntityExist',p)==true and near(call(e,'GetEntityCoords',p,false),origin.x,origin.y,origin.z,.20)
 end
 local hash=call(e,'GetHashKey','DEFAULT_SCRIPTED_CAMERA');ensure(math.type(hash)=='integer' and hash~=0,'Script camera type unavailable')
 local h=call(e,'CreateCamera',hash,false);ensure(integer(h,1,0x7fffffff),'Photo camera creation refused')
 local requested,seen,cleaned,clean=false,false,false,false
 local function release()
  if cleaned then return clean end;cleaned=true
  local ok,exists=pcall(call,e,'DoesCamExist',h)
  if not ok or type(exists)~='boolean' then return false end
  if not exists then clean=true;return true end
  local rOK,rendering=pcall(call,e,'IsCamRendering',h)
  local gOK,gameplay=pcall(call,e,'IsGameplayCamRendering')
  clean=rOK and gOK
  local function remove(name,...)
   local success=pcall(call,e,name,...);if not success then clean=false end
  end
  if (rOK and rendering==true) or (rOK and requested and not seen and gOK and gameplay==true) then remove('RenderScriptCams',false,false,0,true,false,0)end
  remove('SetCamActive',h,false);remove('DestroyCam',h,false)
  clean=clean and call(e,'DoesCamExist',h)==false;return clean
 end
 s.cameraRelease=release
 local function live()
  return stationary() and call(e,'DoesCamExist',h)==true
 end
 ensure(live(),'Photo subject moved or camera unavailable')
 call(e,'SetCamCoord',h,call(e,'vector3',x,y,z),false)
 call(e,'PointCamAtCoord',h,call(e,'vector3',origin.x,origin.y,origin.z+.85))
 call(e,'SetCamFov',h,44)
 ensure(live() and call(e,'IsGameplayCamRendering')==true,'Foreign view acquired before activation')
 call(e,'SetCamActive',h,true);requested=true;call(e,'RenderScriptCams',true,false,0,true,false,0)
 local function matching(fov)
  if not live() then return false end
  local draw=call(e,'IsCamRendering',h)
  if draw==true then seen=true end
  return draw==true and call(e,'IsCamActive',h)==true and call(e,'IsGameplayCamRendering')==false and
   near(call(e,'GetCamCoord',h),x,y,z,.05) and near(call(e,'GetFinalRenderedCamCoord'),x,y,z,.10) and
   finite(call(e,'GetCamFov',h),fov-.5,fov+.5)
 end
 ensure(waitFor(s,1500,50,function()return matching(44)end),'First photo pose/FOV did not render')
 local first,at=captureMetadata(s,permitted,function()return matching(44)end)
 ensure(matching(44),'Photo camera changed; cannot compare')
 call(e,'SetCamFov',h,60)
 ensure(waitFor(s,1500,50,function()return matching(60)end),'Second photo pose/FOV did not render')
 local second,bt=captureMetadata(s,permitted,function()return matching(60)end)
 ensure(first.width==second.width and first.height==second.height,'Capture dimensions changed between photo profiles')
 ensure(release(),'Own photo camera cleanup not verified')
 ensure(waitFor(s,1500,50,function()return call(e,'IsGameplayCamRendering')==true end),'Gameplay camera restoration not verified')
 add(m,'firstFov',44,'deg');add(m,'secondFov',60,'deg');add(m,'jpegWidth',first.width,'px');add(m,'jpegHeight',first.height,'px')
 add(m,'captureA',at,'ms');add(m,'captureB',bt,'ms');add(m,'samePoseConfirmed',true);add(m,'gameplayRestored',true)
 return 'Two consented game-only JPEG metadata witnesses at the same verified rendered camera coordinate and distinct readback FOVs; own camera removed. Images discarded; no pixel/composition, roll, HUD, light or network certification.'
end
local function browser(s,m)
 s.sent=true;ensure(send(s,'qa:media-probe'),'NUI probe message failed')
 ensure(waitFor(s,s.route=='input' and 15000 or 5000,50,function()return s.ack~=nil end),'Scoped page acknowledgement timed out')
 local a=s.ack
 if s.route=='ready'then add(m,'pageReady',a.ready);return 'Own page acknowledged current revision; pre-load/native helper startup not certified.'
 elseif s.route=='overlay'then ensure(math.abs(a.alpha-.45)<.03,'DOM alpha differs');add(m,'computedAlpha',a.alpha);add(m,'visible',a.visible);add(m,'width',a.width,'px');add(m,'height',a.height,'px');return 'Own DOM overlay alpha/layout readback; no in-game compositor, frame-time or pixel certification.'
 elseif s.route=='input'then add(m,'voluntaryButtonCount',a.clickCount);return 'One explicit QA DOM button action acknowledged; raw keyboard/gamepad/ESC ownership unverified.'
 elseif s.route=='phone'then add(m,'languageChanged',a.languageChanged);add(m,'layoutChanged',a.layoutChanged);add(m,'navigationRestored',a.navigationRestored);return 'Synthetic own phone UI language/layout/navigation readback; no actual game phone or replicated animation.'
 elseif s.route=='locale'then add(m,'english',a.english);add(m,'spanish',a.spanish);add(m,'stableIds',a.stableIds);add(m,'layout',a.layout);add(m,'restored',a.restored);return 'Real Inspector shell changed between ES/EN with unchanged case IDs/filters and restored language. Authored catalog/guide text and external trainers are not translated or tested.'
 elseif s.route=='role'then add(m,'profile',a.profile);add(m,'controlsMatch',a.controlsMatch);add(m,'stable',a.stable);add(m,'unauthorizedCallbacksDenied',a.profile=='remote-visual' and tostring(a.denied) or 'not attempted in local grant');return 'Actual private profile DOM controls observed; remote-visual lab additionally rejects private-only NUI callbacks. Public production, role revocation and server-side ACL require separate tests.' end
end
local function dui(s,m)
 local e=s.e
 need(e,{'CreateDui','DestroyDui','IsDuiAvailable','SendDuiMessage','SendDuiMouseMove','SendDuiMouseDown','SendDuiMouseUp','GetDuiHandle'})
 local h=call(e,'CreateDui','nui://vimp-qa-inspector/html/media_dui.html',320,180)
 if not integer(h,1,0x7fffffff) then error('Own DUI creation refused',0)end
 -- A native constructor may yield. A cancelled selection cannot leak a completed handle.
 if not still(s) then pcall(call,e,'DestroyDui',h);error('DUI creation cancelled',0)end
 s.dui=h
 ensure(waitFor(s,5000,50,function()return call(e,'IsDuiAvailable',h)==true end),'Own DUI page did not become available')
 local picture=call(e,'GetDuiHandle',h)
 ensure(type(picture)=='string' and #picture>0 and #picture<=512,'DUI picture name unavailable')
 add(m,'duiAvailable',true)
 local function phase(step)
  ensure(still(s),'DUI cancelled');s.ack=nil;s.duiAwait=step
 end
 local function waitAck()
  ensure(waitFor(s,3000,50,function()return s.ack and s.ack.step==s.duiAwait end),'Own DUI DOM acknowledgement timed out')
 end
 local function message(step)
  phase(step)
  local payload=('{"type":"qa:dui","token":%d,"rev":%d,"caseId":"QA.CLIENT.NUI.DUI","nonce":%d,"step":%d}'):format(s.c.token,s.c.rev,s.nonce,step)
  ensure(call(e,'SendDuiMessage',h,payload)~=false,'Own DUI message refused')
  waitAck()
 end
 message(1);add(m,'firstMessageReadback',true)
 message(2);add(m,'secondMessageReadback',true)
 -- This is the DUI's own browser pointer, not the player's cursor or game
 -- controls. Page fixture is fixed 320x180, button at (24,80), size 120x40.
 phase(3)
 call(e,'SendDuiMouseMove',h,84,100)
 call(e,'SendDuiMouseDown',h,'left')
 ensure(still(s),'DUI cancelled between pointer actions')
 call(e,'SendDuiMouseUp',h,'left')
 waitAck();add(m,'ownDuiPointerClick',true)
 add(m,'declaredWidth',320,'px');add(m,'declaredHeight',180,'px')
 return 'Own DUI page became available, acknowledged two distinct DOM state updates and received one native DUI mouse click. Picture capture/world texture assignment and actual rendered pixels not certified.'
end
function A.run(id,c)
 if not routes[id] or not current(c) or active or (c.mode~='local-visual' and routes[id]~='role') then return false,'Private authorized probe required or previous probe active' end
 local e=c.env or _ENV;if type(e.CreateThread)~='function' or type(e.Wait)~='function' or type(e.GetGameTimer)~='function' then return false,'Runtime thread/timer unavailable' end
 seq=seq+1;local s={id=id,route=routes[id],c=c,e=e,nonce=seq};active=s
 local started,why=pcall(e.CreateThread,function()
  if not still(s)then cleanup(s);if active==s then active=nil end;return end
  local m={};local ok,msg=pcall(function()
   if s.route=='dui'then return dui(s,m)end
   if s.route=='capture' or s.route=='overhead'then return screenshot(s,m)end
   if s.route=='photo'then return photo(s,m)end
   return browser(s,m)
  end)
  local clean=cleanup(s);if s.route=='dui'then add(m,'destroyAndUnavailable',clean)end
  if active==s then active=nil;if current(c) and type(c.report)=='function' then c.report('READBACK',ok and clean and 'INCONCLUSIVE' or 'BLOCKED',ok and clean and msg or 'Media probe blocked: '..(ok and 'cleanup not accepted' or tostring(msg)),m)end end
 end)
 if not started then if active==s then active=nil end;cleanup(s);return false,tostring(why)end
 return true,'Scoped media/readback probe started'
end
