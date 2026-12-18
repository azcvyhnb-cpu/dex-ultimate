import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,writeFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {once} from 'node:events';
import {fileURLToPath} from 'node:url';
import {WebSocket} from 'ws';
import {Client} from '@modelcontextprotocol/client';
import {StdioClientTransport} from '@modelcontextprotocol/client/stdio';
import {LEAN_CORE_TOOLS,capToolOutput} from '../src/server.mjs';
import {TOOLS} from '../src/protocol.mjs';

const fullGrants={inspect:true,edit:true,execute:true};

async function connectFakeDex(url,session,reply){
 const ticket=await (await fetch(url+'/bridge/ticket',{method:'POST',headers:{Authorization:'Bearer '+session.agentToken}})).json();
 const socket=new WebSocket(url.replace('http:','ws:')+'/bridge/ws?ticket='+ticket.ticket,{origin:'http://native-executor'});
 const commands=[];
 let readyResolve;const ready=new Promise(r=>{readyResolve=r;});
 socket.on('message',data=>{
  const message=JSON.parse(data);
  if(message.type==='ready')readyResolve(message);
  if(message.type==='ping')socket.send(JSON.stringify({type:'pong'}));
  if(message.type==='command'){commands.push(message);reply(message,socket);}
 });
 await once(socket,'open');
 socket.send(JSON.stringify({
  type:'hello',
  version:1,
  sessionId:session.sessionId,
  token:session.agentToken,
  capabilities:{commands:TOOLS.map(t=>({name:t.name,grant:t.grant}))},
  toolControls:true,
 }));
 return {ready:await ready,socket,commands};
}

test('capToolOutput trims oversized logs and run payloads unless fullOutput is true',()=>{
 const bigLogs={
  commandId:'c1',
  state:'completed',
  result:{
   entries:Array.from({length:100},(_,i)=>({seq:i+1,level:'info',message:'x'.repeat(200)})),
  },
 };
 const capped=capToolOutput(bigLogs,2000,false);
 assert.equal(capped.result.truncated,true);
 assert.equal(capped.result.totalEntries,100);
 assert.ok(capped.result.entries.length<100&&capped.result.entries.length>0);
 assert.ok(JSON.stringify(capped).length<=2300);
 const uncapped=capToolOutput(bigLogs,2000,true);
 assert.equal(uncapped.result.entries.length,100);
});

test('lean profile exposes 25 core tools while dex_call_tool, auto-wait, output cap, and dex_sync_local_files work end-to-end',async t=>{
 const tmp=await mkdtemp(path.join(tmpdir(),'dex-token-opt-'));
 t.after(()=>rm(tmp,{recursive:true,force:true}));
 await writeFile(path.join(tmp,'chunk1.lua'),'return "chunk1_v1"\n','utf8');
 await writeFile(path.join(tmp,'chunk2.lua'),'return "chunk2_v1"\n','utf8');
 const bigContent='--big\n'+'a'.repeat(65000)+'\nreturn true\n';
 await writeFile(path.join(tmp,'big.lua'),bigContent,'utf8');

 const entry=fileURLToPath(new URL('../dist/dex-mcp.mjs',import.meta.url));
 const transport=new StdioClientTransport({
  command:process.execPath,
  args:[entry],
  env:{...process.env,DEX_MCP_PROFILE:'lean'},
  stderr:'pipe',
 });
 const client=new Client({name:'dex-lean-test',version:'1.0.0'});
 t.after(()=>client.close());
 await client.connect(transport);

 const listed=(await client.listTools()).tools.map(tool=>tool.name).sort();
 assert.deepEqual(listed,[...LEAN_CORE_TOOLS].sort());
 assert.equal(listed.length,25);

 const call=async(name,args={})=>(await client.callTool({name,arguments:args})).structuredContent;
 const pairing=(await call('dex_create_pairing')).pairingCode;
 const [port,code]=pairing.split('.');
 const url='http://127.0.0.1:'+port;
 const session=await (await fetch(url+'/bridge/sessions',{
  method:'POST',
  headers:{Authorization:'Bearer '+code,'Content-Type':'application/json'},
  body:JSON.stringify({grants:fullGrants,info:{placeId:1,userId:2,displayName:'Tester'}}),
 })).json();

 const bridgeFiles=new Map();
 let runPolls=0;
 const peer=await connectFakeDex(url,session,(cmd,socket)=>{
  if(cmd.name==='dex_write_file'){
   bridgeFiles.set(cmd.args.path,cmd.args.text);
   socket.send(JSON.stringify({type:'result',id:cmd.id,ok:true,result:{written:true,bytes:Buffer.byteLength(cmd.args.text,'utf8')}}));
   return;
  }
  if(cmd.name==='dex_get_selection'){
   socket.send(JSON.stringify({type:'result',id:cmd.id,ok:true,result:{selection:['Part1']}}));
   return;
  }
  if(cmd.name==='dex_run_luau'){
   if(cmd.args.source.includes('ASYNC_TEST')){
    socket.send(JSON.stringify({type:'result',id:cmd.id,ok:true,result:{status:'running',runId:'r_async'}}));
    return;
   }
   if(cmd.args.source.includes('HUGE_OUTPUT')){
    socket.send(JSON.stringify({type:'result',id:cmd.id,ok:true,result:{status:'completed',runId:'r_huge',returns:['Z'.repeat(15000)]}}));
    return;
   }
   socket.send(JSON.stringify({type:'result',id:cmd.id,ok:true,result:{status:'completed',runId:'r_reload',returns:[{reloaded:3,ok:true}]}}));
   return;
  }
  if(cmd.name==='dex_get_run'){
   runPolls++;
   const done=runPolls>=2;
   socket.send(JSON.stringify({
    type:'result',
    id:cmd.id,
    ok:true,
    result:done?{status:'completed',runId:cmd.args.runId,returns:['async_done']}:{status:'running',runId:cmd.args.runId},
   }));
   return;
  }
  socket.send(JSON.stringify({type:'result',id:cmd.id,ok:true,result:{}}));
 });
 t.after(()=>peer.socket.terminate());

 // Dex client UI still receives full 340+ command catalog even in lean MCP mode
 assert.ok(peer.ready.tools.length>300);

 // 1. Specialized non-core tool works seamlessly via dex_call_tool
 const viaGateway=await call('dex_call_tool',{name:'dex_get_selection',arguments:{sessionId:session.sessionId}});
 assert.equal(viaGateway.state,'completed');
 assert.deepEqual(viaGateway.result.selection,['Part1']);

 // 2. dex_run_luau auto-waits until running -> completed in a single MCP turn
 const waited=await call('dex_run_luau',{sessionId:session.sessionId,source:'-- ASYNC_TEST',waitMs:3000});
 assert.equal(waited.state,'completed');
 assert.equal(waited.result.status,'completed');
 assert.deepEqual(waited.result.returns,['async_done']);
 assert.ok(runPolls>=2);

 // 3. dex_run_luau caps huge output by default, unless fullOutput=true
 const hugeCapped=await call('dex_run_luau',{sessionId:session.sessionId,source:'-- HUGE_OUTPUT'});
 assert.equal(hugeCapped.result.truncated,true);
 assert.ok(JSON.stringify(hugeCapped).length<=8400);
 const hugeFull=await call('dex_run_luau',{sessionId:session.sessionId,source:'-- HUGE_OUTPUT',fullOutput:true});
 assert.equal(hugeFull.result.truncated,undefined);
 assert.equal(hugeFull.result.returns[0].length,15000);

 // 4. dex_sync_local_files uploads all files on 1st call (including slicing >64KB), skips unchanged on 2nd call, and reloads
 const sync1=await call('dex_sync_local_files',{
  sessionId:session.sessionId,
  localDir:tmp,
  files:['chunk1.lua','chunk2.lua','big.lua'],
  reloadChunks:true,
  startPaused:true,
 });
 assert.equal(sync1.state,'completed');
 assert.equal(sync1.result.synced.length,3);
 assert.equal(sync1.result.skippedUnchanged.length,0);
 assert.equal(bridgeFiles.get('chunk1.lua'),'return "chunk1_v1"\n');
 assert.ok(bridgeFiles.has('big.lua.part1')&&bridgeFiles.has('big.lua.part2'));
 assert.equal(sync1.result.reload.status,'completed');

 const writesAfterFirst=peer.commands.filter(c=>c.name==='dex_write_file').length;
 assert.equal(writesAfterFirst,4); // chunk1 + chunk2 + big.part1 + big.part2

 // Modify only chunk2.lua -> 2nd sync should send ONLY chunk2.lua (1 write!)
 await writeFile(path.join(tmp,'chunk2.lua'),'return "chunk2_v2"\n','utf8');
 const sync2=await call('dex_sync_local_files',{
  sessionId:session.sessionId,
  localDir:tmp,
  files:['chunk1.lua','chunk2.lua','big.lua'],
  reloadChunks:false,
 });
 assert.equal(sync2.state,'completed');
 assert.deepEqual(sync2.result.synced,['chunk2.lua']);
 assert.deepEqual(sync2.result.skippedUnchanged,['chunk1.lua','big.lua']);
 const writesAfterSecond=peer.commands.filter(c=>c.name==='dex_write_file').length;
 assert.equal(writesAfterSecond,5);

 // Path traversal must be rejected
 const badPath=await client.callTool({
  name:'dex_sync_local_files',
  arguments:{sessionId:session.sessionId,localDir:tmp,files:['../outside.lua']},
 });
 assert.equal(badPath.isError,true);
 assert.equal(badPath.structuredContent.error.code,'invalid_arguments');
});
