use std::net::{Ipv4Addr, SocketAddrV4, UdpSocket};
use std::time::{Duration, Instant};
use std::io::ErrorKind;
use vimp_proto::{blob,client::Client,Pose};

#[derive(Debug)] enum V { Nil, Bool(bool), Int(i64), Str(String), Arr(Vec<V>) }
fn take<'a>(r:&mut &'a [u8],n:usize)->Option<&'a [u8]>{if n>r.len(){return None}let (a,b)=r.split_at(n);*r=b;Some(a)}
fn number(r:&mut &[u8],n:usize)->Option<u64>{let mut v=0u64;for b in take(r,n)?{v=(v<<8)|*b as u64}Some(v)}
fn value(r:&mut &[u8],depth:usize)->Option<V>{
 if depth>8{return None}let n=number(r,1)? as u8;
 let str_len=match n{0xa0..=0xbf=>Some((n&31) as usize),0xd9=>Some(number(r,1)? as usize),0xda=>Some(number(r,2)? as usize),0xdb=>Some(number(r,4)? as usize),_=>None};
 if let Some(len)=str_len{if len>4096{return None}return Some(V::Str(std::str::from_utf8(take(r,len)?).ok()?.to_owned()))}
 let arr_len=match n{0x90..=0x9f=>Some((n&15) as usize),0xdc=>Some(number(r,2)? as usize),0xdd=>Some(number(r,4)? as usize),_=>None};
 if let Some(len)=arr_len{if len>1024{return None}let mut a=Vec::with_capacity(len);for _ in 0..len{a.push(value(r,depth+1)?)}return Some(V::Arr(a))}
 match n{0xc0=>Some(V::Nil),0xc2=>Some(V::Bool(false)),0xc3=>Some(V::Bool(true)),0..=0x7f=>Some(V::Int(n as i64)),0xcc=>Some(V::Int(number(r,1)? as i64)),0xcd=>Some(V::Int(number(r,2)? as i64)),0xce=>Some(V::Int(number(r,4)? as i64)),0xcf=>Some(V::Int(i64::try_from(number(r,8)?).ok()?)),0xd0=>Some(V::Int(number(r,1)? as i8 as i64)),0xd1=>Some(V::Int(number(r,2)? as i16 as i64)),0xd2=>Some(V::Int(number(r,4)? as i32 as i64)),0xd3=>Some(V::Int(number(r,8)? as i64)),0xe0..=0xff=>Some(V::Int(n as i8 as i64)),_=>None}
}
fn arr(raw:&[u8])->Option<Vec<V>>{let mut r=raw;if let V::Arr(a)=value(&mut r,0)?{if r.is_empty(){return Some(a)}}None}
fn s(v:&V)->Option<&str>{if let V::Str(t)=v{Some(t)}else{None}}
fn i(v:&V,n:i64)->bool{matches!(v,V::Int(x) if *x==n)}
const P:&str="vimp-qa-inspector:";
fn send(cl:&mut Client,name:&str,args:&[u8]){cl.send_blob(blob::KIND_EVENT,&blob::event(&format!("{P}{name}"),args));}
struct Peer { c:Client, sock:UdpSocket, ready:bool, alive:bool, pos:f32 }
impl Peer{
 fn new(name:&str,port:u16,pos:f32)->Result<Self,String>{
  let sock=UdpSocket::bind(SocketAddrV4::new(Ipv4Addr::LOCALHOST,0)).map_err(|e|e.to_string())?;
  sock.connect(SocketAddrV4::new(Ipv4Addr::LOCALHOST,port)).map_err(|e|e.to_string())?;
  sock.set_nonblocking(true).map_err(|e|e.to_string())?;
  Ok(Self{c:Client::new(name),sock,ready:false,alive:true,pos})
 }
 fn tick(&mut self,now:u64)->Result<(),String>{
  if !self.alive{return Ok(())}
  let mut buf=[0u8;1500];
  loop{match self.sock.recv(&mut buf){Ok(n)=>self.c.on_datagram(&buf[..n],now),Err(e) if e.kind()==ErrorKind::WouldBlock=>break,Err(e)=>return Err(e.to_string())}}
  if self.c.refused.is_some(){return Err("peer refused".into())}
  if let Some(id)=self.c.id{
   self.c.send_move(id,Pose{pos:[self.pos,0.,0.],..Pose::default()},now);
  }
  for d in self.c.tick(now){self.sock.send(&d).map_err(|e|e.to_string())?;}
  for (kind,raw) in std::mem::take(&mut self.c.blobs){
   if kind!=blob::KIND_EVENT{continue}
   let Some((name,raw_args))=blob::read_event(&raw) else{continue};
   if name!=format!("{P}permission"){continue}
   let Some(a)=arr(&raw_args) else{return Err("permission payload malformed".into())};
   if a.len()<3||!matches!(a[0],V::Bool(true))||s(&a[2])!=Some("local-visual"){return Err("ordinary local grant refused".into())}
   self.ready=true;
  }
  Ok(())
 }
 fn bye(&mut self){if self.alive{let _=self.sock.send(&self.c.bye());self.alive=false;}}
}
fn main(){if let Err(e)=run(){eprintln!("BLOCKED: {e}");std::process::exit(2)}}
fn run()->Result<(),String>{
 let port=std::env::args().nth(1).ok_or("missing port")?.parse::<u16>().map_err(|_|"invalid port")?;
 if port==0{return Err("invalid port".into())}
 let names=["qa-scope-watcher","qa-scope-near","qa-scope-target","qa-scope-far"];
 let pos=[0.,10.,5000.,5020.];
 let mut peers=Vec::new();for (n,p) in names.iter().zip(pos){peers.push(Peer::new(n,port,p)?);}
 let start=Instant::now();
 let spin=|peers:&mut Vec<Peer>,ms:u64|->Result<(),String>{
  let t=Instant::now();while t.elapsed().as_millis()<(ms as u128){
   let now=start.elapsed().as_millis() as u64;
   for p in peers.iter_mut(){p.tick(now)?;}
   std::thread::sleep(Duration::from_millis(25));
  }Ok(())
 };
 // Every live peer goes through the standard protocol's welcome.
 for _ in 0..60{spin(&mut peers,200)?;if peers.iter().all(|p|p.c.id.is_some()){break}}
 let ids:Vec<u16>=peers.iter().map(|p|p.c.id.ok_or("welcome timeout")).collect::<Result<Vec<_>,_>>()?;
 if ids.iter().collect::<std::collections::BTreeSet<_>>().len()!=4{return Err("nonunique peer IDs".into())}
 println!("WELCOME {} {} {} {}",ids[0],ids[1],ids[2],ids[3]);
 for p in peers.iter_mut(){p.c.hello_latent();p.c.send_blob(blob::KIND_HELLO_SCRIPTS,&[]);}
 // Supervisor grants all four using ordinary Inspector console commands.
 let grant=ids.iter().map(u16::to_string).collect::<Vec<_>>().join(" ");
 let mut granted=false;
 for _ in 0..150{spin(&mut peers,200)?;if std::fs::read_to_string("grant-ready.txt").ok().as_deref().map(str::trim)==Some(&grant){granted=true;break}}
 if !granted{return Err("grant marker timeout".into())}
 for p in peers.iter_mut(){send(&mut p.c,"request",&[0x90]);}
 for _ in 0..75{spin(&mut peers,200)?;if peers.iter().all(|p|p.ready){break}}
 if !peers.iter().all(|p|p.ready){return Err("missing ordinary permissions".into())}
 println!("ALL_GRANTED");
 let phase=|label:&str,want:[bool;3],peers:&mut Vec<Peer>|->Result<(),String>{
  println!("STAGE {label}");
  let mut ready=false;
  for _ in 0..100{
   spin(peers,100)?;
   if std::fs::read_to_string("stage-ready.txt").ok().as_deref().map(str::trim)==Some(label){ready=true;break}
  }
  if !ready{return Err(format!("phase command timeout: {label}"))}
  spin(peers,2200)?;
  // Repeated membership across 5 samples, not server log or one packet.
  for _ in 0..5{
   spin(peers,200)?;
   let got=[peers[0].c.remotes.contains_key(&ids[1]),peers[0].c.remotes.contains_key(&ids[2]),peers[0].c.remotes.contains_key(&ids[3])];
   let reverse=peers[2].alive&&peers[2].c.remotes.contains_key(&ids[0]);
   if got!=want||reverse{return Err(format!("{label} wanted {want:?}, got {got:?}, reverse={reverse}"))}
  }
  println!("WITNESS {label} {want:?} reverse=false samples=5");
  Ok(())
 };
 let result:Result<(),String>=(||{
  phase("baseline",[true,false,false],&mut peers)?;
  phase("watch",[true,true,true],&mut peers)?;
  phase("bucket",[true,false,false],&mut peers)?;
  phase("restorebucket",[true,true,true],&mut peers)?;
  phase("retarget",[true,false,false],&mut peers)?;
  phase("watchagain",[true,true,true],&mut peers)?;
  phase("stop",[true,false,false],&mut peers)?;
  phase("watchleave",[true,true,true],&mut peers)?;
  peers[2].bye();spin(&mut peers,1000)?;
  phase("targetleft",[true,false,false],&mut peers)?;
  Ok(())
 })();
 for p in peers.iter_mut(){p.bye();}
 result?;
 println!("TERMINAL SCOPE PASS VISUAL_NOT_RUN VOICE_NOT_RUN");
 Ok(())
}
