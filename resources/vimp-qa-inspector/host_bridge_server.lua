-- Private host bridge: request/ready/lease/cancel only, all names generated here.
-- No commands, paths, executable options, source directories or arbitrary payloads from clients.
QAHostBridge={}
local A=QAHostBridge
local prefix='host_bridge_runtime/'
local function validInt(n) return type(n)=='number' and n%1==0 and n>=1 and n<=2147483647 end
local function hex(s) return type(s)=='string' and #s==32 and s:match('^[0-9a-f]+$')~=nil end
local function elapsed(t,old) return (t-old)&0xffffffff end
local terminal={PASS=true,FAIL=true,BLOCKED=true,INCONCLUSIVE=true,ABORTED=true}
local completeServerCases={['EXT.SRV.D04']=true,['EXT.SRV.D06']=true}
local function exact(o,keys,n)
    if type(o)~='table' then return false end
    local c=0;for k in pairs(o) do if not keys[k] then return false end;c=c+1 end
    return c==n
end
function A.new(env)
    return setmetatable({env=env,selected={},lastTag={},seq=0,job=nil}, {__index=A})
end
function A:decode(text,max)
    if type(text)~='string' or #text>max then return nil end
    local ok,o=pcall(self.env.decode,text);if ok and type(o)=='table' then return o end
end
function A:read(path)
    local ok,v=pcall(self.env.read,path);if ok and type(v)=='string' then return v end
end
function A:write(path,value)
    local ok,v=pcall(self.env.write,path,value);return ok and v==true
end
function A:session()
    local v=self:decode(self:read(prefix..'session.json'),256)
    if exact(v,{schema=true,session=true,active=true},3) and v.schema==1 and v.active==true and hex(v.session) then return v.session end
end
function A:registry()
    -- Parsed from the exact manifest the Python runner uses. Never accept catalog-only or client-supplied recipes.
    local m=self:decode(self:read('host/headless_cases.json'),1024*1024)
    if not m or type(m.cases)~='table' then return nil end
    local out,complete={},{};local count=0
    for id,c in pairs(m.cases) do
        if type(id)~='string' or not self.env.catalog[id] or type(c)~='table' or (c.mode~='bot_socket' and c.mode~='sim_tests' and c.mode~='real_fixture' and c.mode~='bot_scenario' and c.mode~='cpp_mapper' and c.mode~='cpp_pause' and c.mode~='cpp_outfit' and c.mode~='candidate_tests' and c.mode~='scope_fixture' and c.mode~='resource_loadscreen' and c.mode~='native_unit') then return nil end
        count=count+1;if count>1000 then return nil end
        out[id]=c.mode
        if c.complete_server==true and c.mode=='real_fixture' and completeServerCases[id] then complete[id]=true end
    end
    return out,complete
end
function A:available(id)
    if not self.env.authorize(id) or not self:session() then return nil end
    local m=self:registry();if not m then return nil end
    local ids={};for _,c in ipairs(self.env.ordered) do if m[c.id] then ids[#ids+1]=c.id end end
    if #ids>0 then return ids end
end
function A:notify(j,status,completeServer)
    self.env.notify(j.id,j.case,j.rev,j.tag,status,j.nonce,completeServer==true)
end
function A:cancelJob(j,notify)
    self:write(j.path..'.cancel',j.nonce)
    if self.job==j then self.job=nil end
    if notify then self:notify(j,'ABORTED') end
end
function A:select(id,case,rev)
    local old=self.selected[id]
    if old and rev<=old.rev then return old.case==case and old.rev==rev end
    if self.job and self.job.id==id then self:cancelJob(self.job,false) end
    self.selected[id]={case=case,rev=rev};return true
end
function A:revoke(id)
    if self.job and self.job.id==id then self:cancelJob(self.job,false) end
    self.selected[id]=nil;self.lastTag[id]=nil
end
function A:start(id,case,rev,tag)
    if not self.env.authorize(id) or not validInt(rev) or not validInt(tag) or type(case)~='string' then return false end
    local selected=self.selected[id]
    if not selected or selected.case~=case or selected.rev~=rev or tag<=(self.lastTag[id] or 0) then return false end
    self.lastTag[id]=tag
    local j={id=id,case=case,rev=rev,tag=tag,at=self.env.now(),seen=self.env.now(),nonce=''}
    local m,complete=self:registry();local session=self:session()
    if self.job or not session or not m or not m[case] then self:notify(j,'BLOCKED');return false end
    local base=prefix..'sessions/'..session..'/';local nonce
    for _=1,4 do
        self.seq=(self.seq+1)&0xffffffff
        local n=('%08x%08x%08x%08x'):format(j.at&0xffffffff,self.seq,math.random(0,0x7fffffff),math.random(0,0x7fffffff))
        if not self:read(base..'requests/'..n..'.json') and not self:read(base..'reports/'..n..'.json') then nonce=n;break end
    end
    if not nonce then self:notify(j,'BLOCKED');return false end
    j.nonce=nonce;j.session=session;j.path=base..'requests/'..nonce;j.report=base..'reports/'..nonce..'.json'
    j.completeServer=complete and complete[case]==true
    j.limit=(m[case]=='bot_socket' or m[case]=='bot_scenario') and 185000 or (m[case]=='real_fixture' or m[case]=='cpp_mapper' or m[case]=='cpp_pause' or m[case]=='cpp_outfit' or m[case]=='candidate_tests' or m[case]=='resource_loadscreen' or m[case]=='native_unit') and 240000 or 930000
    local ok,raw=pcall(self.env.encode,{caseId=case,nonce=nonce,session=session})
    -- A ready marker is written LAST; the host will never consume an incomplete request document.
    if not ok or type(raw)~='string' or #raw>512 or not self:write(j.path..'.json',raw) or
       not self:write(j.path..'.lease',nonce) or not self:write(j.path..'.ready',nonce) then
        self:write(j.path..'.cancel',nonce);self:notify(j,'BLOCKED');return false
    end
    self.job=j;self:notify(j,'RUNNING');return true
end
local function matches(j,id,case,rev,tag)
    return j and j.id==id and j.case==case and j.rev==rev and j.tag==tag
end
function A:pulse(id,case,rev,tag)
    local j=self.job
    if not matches(j,id,case,rev,tag) or not self.env.authorize(id) then return false end
    j.seen=self.env.now();return true
end
function A:cancel(id,case,rev,tag)
    local j=self.job;if not matches(j,id,case,rev,tag) then return false end
    self:cancelJob(j,self.env.authorize(id));return true
end
function A:tick()
    local j=self.job;if not j then return end
    local t=self.env.now()
    if not self.env.authorize(j.id) then self:cancelJob(j,false);return end
    if elapsed(t,j.seen)>8000 then self:cancelJob(j,true);return end
    if self:session()~=j.session or elapsed(t,j.at)>j.limit or (not j.started and elapsed(t,j.at)>20000) then
        self:write(j.path..'.cancel',j.nonce);self.job=nil;self:notify(j,'BLOCKED');return
    end
    if not self:write(j.path..'.lease',j.nonce) then self:cancelJob(j,true);return end
    local v=self:decode(self:read(j.report),512)
    local complete=type(v)=='table' and v.complete_server==true
    local keys={schema=true,session=true,nonce=true,caseId=true,headless_status=true,visual_status=true}
    if complete then keys.complete_server=true end
    if not exact(v,keys,complete and 7 or 6) or v.schema~=1 or v.session~=j.session or v.nonce~=j.nonce or v.caseId~=j.case or v.visual_status~='NOT_RUN' then return end
    if complete and (not j.completeServer or v.headless_status~='PASS') then return end
    if v.headless_status=='RUNNING' then j.started=true;return end
    if terminal[v.headless_status] then self.job=nil;self:notify(j,v.headless_status,complete) end
end
