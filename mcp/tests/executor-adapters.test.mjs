import assert from 'node:assert/strict';
import test from 'node:test';
import {createMcpServer} from '../src/server.mjs';
import {adaptImportedTool} from '../src/executor-adapters.mjs';
import {importedTools} from '../third-party/executor-mcp/tools.mjs';

test('executor adapters extend RakNet spy/blocker with incoming hooks and Real/Synapse actor fallbacks', async () => {
  const byName = new Map(importedTools.map(t => [t.name, adaptImportedTool(t)]));

  const spy = byName.get('packet-spy');
  assert.ok(spy.input.shape.direction, 'packet-spy exposes direction input');
  let capturedSource = '';
  const fakeCtx = {
    async runLuau(source) {
      capturedSource = source;
      return { started: true, direction: 'both', incomingSupported: true };
    },
  };
  const spyOut = await spy.execute({ action: 'start', direction: 'both', limit: 20, previewBytes: 32 }, fakeCtx);
  assert.equal(spyOut.data.started, true);
  assert.match(capturedSource, /add_receive_hook/);
  assert.match(capturedSource, /RakNet/);

  const blocker = byName.get('block-packets');
  assert.ok(blocker.input.shape.direction, 'block-packets exposes direction input');
  await blocker.execute({ action: 'start', direction: 'incoming', minSize: 64 }, fakeCtx);
  assert.match(capturedSource, /add_receive_hook/);

  const actorCaps = byName.get('actor-capabilities');
  await actorCaps.execute({}, fakeCtx);
  assert.match(capturedSource, /getactorfromstate/);
  assert.match(capturedSource, /getactorthreads/);
  assert.match(capturedSource, /getstateenv/);
  assert.match(capturedSource, /run_on_thread/);

  const execState = byName.get('execute-lua-state');
  const denied = await execState.execute({ state: 'current', source: 'return 1', confirm: false }, fakeCtx);
  assert.equal(denied.isError, true);
  await execState.execute({ state: 'current', source: 'return 1', arguments: ['ok', 42], confirm: true }, fakeCtx);
  assert.match(capturedSource, /__runOnActor/);
  assert.match(capturedSource, /__runOnThread/);
});

test('all MCP tools pass quality audit with zero below-threshold or F-grade entries', async () => {
  let auditCallback;
  const originalSet = Map.prototype.set;
  Map.prototype.set = function (key, value) {
    if (key === 'dex_tool_quality_audit' && value?.callback) auditCallback = value.callback;
    return originalSet.call(this, key, value);
  };
  const server = createMcpServer({ summaries: () => [], getDiagnostics: () => ({}), policyTargets: () => [] }, { profile: 'full' });
  Map.prototype.set = originalSet;
  try {
    assert.equal(typeof auditCallback, 'function');
    const report = await auditCallback({ limit: 50 }, { mcpReq: { signal: new AbortController().signal } });
    const agg = report.result.aggregate;
    assert.ok(agg.tools >= 360);
    assert.equal(agg.belowThreshold, 0);
    assert.equal(agg.effectiveUndocumentedFields, 0);
    assert.equal(agg.byGrade.F, 0);
    assert.ok(agg.averageScore >= 90);
  } finally {
    await server.close();
  }
});
