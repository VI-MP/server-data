-- Optional game-only witness. No file/network API and no desktop/audio capture.
-- Native returns a bounded JPEG data URL, which is sent only to this resource's NUI.
QASnapshot={}
local seq=0
local pending
local function elapsed(a,b)return (a-b)&0xffffffff end
local function current(p)
    if pending~=p then return false end
    local ok,v=pcall(p.ctx.current)
    return ok and v==true
end
local function finish(p,status,reason,meta)
    if pending~=p or p.result then return end
    p.result={status=status,reason=reason,visual='NOT_CERTIFIED'}
    if meta then for k,v in pairs(meta) do p.result[k]=v end end
end
function QASnapshot.cancel()
    local p=pending;pending=nil
    if p and not p.result then pcall(SendNUIMessage,{type='qa:snapshot-cancel',token=p.ctx.token,rev=p.ctx.rev,caseId=p.ctx.caseId,nonce=p.nonce}) end
end
function QASnapshot.start(ctx)
    QASnapshot.cancel()
    seq=seq+1
    local p={ctx=ctx,nonce=seq,at=GetGameTimer()};pending=p
    if not current(p) or type(TakeVimpScreenshot)~='function' or type(QAMedia)~='table' or type(QAMedia.jpegMetadata)~='function' then
        finish(p,'BLOCKED','Game-only capture capability or local fixture unavailable.');return
    end
    -- Ask local browser to reserve a bounded storage transaction before grabbing bytes.
    local ok=pcall(SendNUIMessage,{type='qa:snapshot-prepare',token=ctx.token,rev=ctx.rev,caseId=ctx.caseId,nonce=p.nonce})
    if not ok then finish(p,'BLOCKED','Local NUI preparation unavailable.') end
end
local function matches(p,d)
    return p and type(d)=='table' and d.token==p.ctx.token and d.rev==p.ctx.rev and d.caseId==p.ctx.caseId and d.nonce==p.nonce
end
function QASnapshot.ack(d)
    local p=pending
    if not matches(p,d) or p.result or not current(p) or elapsed(GetGameTimer(),p.at)>=6000 then return false end
    if d.action=='blocked' then finish(p,'BLOCKED','Local NUI storage or JPEG validation failed.');return true end
    if d.action=='ready' and not p.requested then
        p.requested=true
        local function receive(data,err)
            if not current(p) or p.result then return end
            if not p.requestAccepted then
                if not p.early then p.early={data=data,err=err} end
                return
            end
            if not current(p) or p.result or p.sent or elapsed(GetGameTimer(),p.at)>=6000 then return end
            local good,meta=pcall(QAMedia.jpegMetadata,data)
            if err~=nil or not good or not meta then finish(p,'BLOCKED','Screenshot failed bounded JPEG validation.');return end
            p.meta=meta;p.sent=true
            local sent=pcall(SendNUIMessage,{type='qa:snapshot-data',token=p.ctx.token,rev=p.ctx.rev,caseId=p.ctx.caseId,nonce=p.nonce,
                jpeg=data,width=meta.width,height=meta.height,encodedBytes=meta.encodedBytes})
            if not sent then finish(p,'BLOCKED','Local NUI delivery failed.') end
        end
        local ok,id=pcall(TakeVimpScreenshot,{width=320,quality=.75},receive)
        if not ok or type(id)~='number' or id%1~=0 or id<=0 or id>0xffffffff then p.early=nil;finish(p,'BLOCKED','Screenshot request rejected.')
        else
            p.requestAccepted=true;local early=p.early;p.early=nil;if early then receive(early.data,early.err) end
        end
        return true
    end
    if d.action=='stored' and p.sent and p.meta and type(d.ref)=='number' and d.ref%1==0 and d.ref>0 and d.ref<=0x7fffffff
        and d.width==p.meta.width and d.height==p.meta.height and type(d.bytes)=='number' and d.bytes%1==0 and d.bytes>0 and d.bytes<=393216 and d.bytes<=math.floor(p.meta.encodedBytes*3/4) and d.bytes>=math.floor(p.meta.encodedBytes*3/4)-2 then
        local runId=type(d.runId)=='string' and #d.runId==32 and d.runId:match('^[0-9a-f]+$') and d.runId or nil
        local hash=type(d.sha256)=='string' and #d.sha256==64 and d.sha256:match('^[0-9a-f]+$') and d.sha256 or nil
        if not runId or not hash then return false end
        finish(p,'STORED','Local game back-buffer witness; does not certify animation or network sync.',{
            ref=d.ref,runId=runId,sha256=hash,width=d.width,height=d.height,bytes=d.bytes,encodedBytes=p.meta.encodedBytes,latency_ms=elapsed(GetGameTimer(),p.at)})
        return true
    end
    return false
end
function QASnapshot.poll()
    local p=pending;if not p then return nil end
    if not p.result and (not current(p) or elapsed(GetGameTimer(),p.at)>=6000) then
        pcall(SendNUIMessage,{type='qa:snapshot-cancel',token=p.ctx.token,rev=p.ctx.rev,caseId=p.ctx.caseId,nonce=p.nonce})
        finish(p,'BLOCKED','Capture consent, current fixture, or local evidence deadline expired.')
    end
    local result=p.result
    if result then if result.status~='STORED' then pcall(SendNUIMessage,{type='qa:snapshot-cancel',token=p.ctx.token,rev=p.ctx.rev,caseId=p.ctx.caseId,nonce=p.nonce}) end;pending=nil end
    return result
end
