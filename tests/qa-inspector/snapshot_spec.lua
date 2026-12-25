-- Synthetic JPEG fixture; no real game or screen data.
local TEST_JPEG='data:image/jpeg;base64,/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAAEAAgDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDxGiiitjI//9k='
dofile('resources/vimp-qa-inspector/media_qa.lua')
dofile('resources/vimp-qa-inspector/snapshot_qa.lua')
local t,live,shots,events,callback=0,true,0,{},nil
function GetGameTimer()return t end
function SendNUIMessage(d)events[#events+1]=d end
local count=0;local function check(v,why)assert(v,why);count=count+1 end
local ctx={token=3,rev=5,caseId='F1',current=function()return live end}
local function ack(action,extra)
 local p=events[1];local d={token=p.token,rev=p.rev,caseId=p.caseId,nonce=p.nonce,action=action}
 for k,v in pairs(extra or {})do d[k]=v end;return QASnapshot.ack(d)
end
local function start()events={};QASnapshot.start(ctx);check(events[1].type=='qa:snapshot-prepare','only local prepare first')end
function TakeVimpScreenshot(o,cb)check(o.width==320 and o.quality==.75,'verified bounded params');shots=shots+1;callback=cb;return 1 end
start();check(shots==0,'no native until NUI storage ready')
check(not ack('ready',{rev=4}),'stale rev')
check(ack('ready') and shots==1,'ready triggers one native')
check(not ack('ready') and shots==1,'duplicate ready rejected')
callback(TEST_JPEG,nil);check(events[2].type=='qa:snapshot-data' and events[2].width==8,'validated JPEG local NUI only')
callback(TEST_JPEG,nil);check(#events==2,'duplicate callback ignored')
local d=events[2];local bytes=math.floor(d.encodedBytes*3/4)-1
check(not ack('stored',{ref=1,width=9,height=d.height,bytes=bytes}),'dimensions mismatch')
check(not ack('stored',{ref=1,width=8,height=d.height,bytes=1}),'byte size mismatch')
check(not ack('stored',{ref=1,width=d.width,height=d.height,bytes=bytes}),'missing immutable metadata rejected')
check(ack('stored',{ref=1,width=d.width,height=d.height,bytes=bytes,runId=string.rep('a',32),sha256=string.rep('b',64)}),'metadata ACK')
local r=QASnapshot.poll();check(r.status=='STORED' and r.ref==1 and r.runId==string.rep('a',32) and r.sha256==string.rep('b',64) and r.visual=='NOT_CERTIFIED' and r.jpeg==nil,'stored result metadata only')
start();check(ack('blocked') and QASnapshot.poll().status=='BLOCKED' and shots==1,'storage blocked before native')
start();check(ack('ready'),'second native accepted');live=false;callback(TEST_JPEG,nil);check(#events==1,'revoked late callback discarded');check(QASnapshot.poll().status=='BLOCKED','cancelled evidence blocked')
live=true;start();check(ack('ready'),'third native accepted');QASnapshot.cancel();callback(TEST_JPEG,nil);check(events[2].type=='qa:snapshot-cancel' and #events==2,'cancel prevents later payload')
start();t=t+6001;check(QASnapshot.poll().status=='BLOCKED','timeout fails closed')
function TakeVimpScreenshot(o,cb)cb(TEST_JPEG,nil);return 0 end
start();check(ack('ready') and #events==1 and QASnapshot.poll().status=='BLOCKED','rejected native request never delivers synchronous bytes')
function TakeVimpScreenshot(o,cb)cb(TEST_JPEG,nil);return 1 end
start();check(ack('ready') and events[2].type=='qa:snapshot-data','valid synchronous native callback accepted')
QASnapshot.cancel()
print('snapshot native module: '..count..' PASS (synthetic JPEG)')
