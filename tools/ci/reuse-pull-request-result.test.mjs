import assert from 'node:assert/strict';
import { test } from 'node:test';
import { findReusableRun, testedStateName } from './reuse-pull-request-result.mjs';

const commit = { sha: 'merged', parent: 'parent', before: 'parent', tree: 'tree', title: 'feat: add x (#7)' };
const allJobs = { Core: true, App: true, Android: true };
const run = (run_number, conclusion) => ({ id: run_number, run_number, conclusion });

/** A repository in which #7 was tested in run 5 and may be reused. */
function repository(changes = {}) {
  const state = {
    pull: { merged: true, merge_commit_sha: 'merged', head: { sha: 'head' } },
    pullRuns: [run(5, 'success')],
    parentRuns: [run(4, 'success')],
    artifacts: [{ name: testedStateName('parent', 'tree') }],
    results: { ci: 'success', Core: 'success', App: 'success', Android: 'success' },
    ...changes,
  };
  return async path => {
    if (path === 'pulls/7') return state.pull;
    if (path.includes('event=pull_request&head_sha=head&')) return { workflow_runs: state.pullRuns };
    if (path.includes('event=push&head_sha=parent&')) return { workflow_runs: state.parentRuns };
    if (path.startsWith('actions/runs/5/artifacts')) return { artifacts: state.artifacts };
    if (path.startsWith('actions/runs/5/jobs')) {
      return { jobs: Object.entries(state.results).map(([name, conclusion]) => ({ name, conclusion })) };
    }
    throw new Error(`Unexpected request: ${path}`);
  };
}

const reuses = async (changes, jobs = allJobs, pushed = commit) =>
  (await findReusableRun(pushed, jobs, repository(changes))).run !== null;

test('reuses the run that tested exactly this file state', async () => {
  assert.equal(await reuses(), true);
});

test('does not need the commit before when the pull request ran every job', async () => {
  assert.equal(await reuses({ parentRuns: [run(4, 'failure')] }), true);
});

test('refuses another file state or another parent', async () => {
  assert.equal(await reuses({ artifacts: [{ name: testedStateName('parent', 'other') }] }), false);
  assert.equal(await reuses({ artifacts: [{ name: testedStateName('older', 'tree') }] }), false);
  assert.equal(await reuses({ artifacts: [] }), false);
});

test('refuses a needed job that did not succeed in the pull request', async () => {
  for (const conclusion of ['skipped', 'failure', 'cancelled', null]) {
    const results = { ci: 'success', Core: 'success', App: conclusion, Android: 'success' };
    assert.equal(await reuses({ results }), false, `${conclusion}`);
  }
  assert.equal(await reuses({ results: { ci: 'success', Core: 'success', Android: 'success' } }), false, 'missing');
});

test('covers a skipped job only by a successful commit before it', async () => {
  const jobs = { Core: false, App: false, Android: true };
  const results = { ci: 'success', Core: 'skipped', App: 'skipped', Android: 'success' };
  assert.equal(await reuses({ results }, jobs), true);
  for (const parentRuns of [[], [run(4, null)], [run(4, 'cancelled')], [run(3, 'success'), run(4, 'failure')]]) {
    assert.equal(await reuses({ results, parentRuns }, jobs), false);
  }
});

test('uses only the newest run of the pull request', async () => {
  assert.equal(await reuses({ pullRuns: [run(5, 'success'), run(6, 'failure')] }), false);
  assert.equal(await reuses({ pullRuns: [run(5, 'success'), run(6, null)] }), false);
  assert.equal(await reuses({ pullRuns: [] }), false);
});

test('refuses a commit that is not the merge of its pull request', async () => {
  assert.equal(await reuses({}, allJobs, { ...commit, title: 'feat: add x' }), false);
  assert.equal(await reuses({}, allJobs, { ...commit, before: 'older' }), false);
  assert.equal(await reuses({ pull: { merged: true, merge_commit_sha: 'other', head: { sha: 'head' } } }), false);
  assert.equal(await reuses({ pull: { merged: false, merge_commit_sha: 'merged', head: { sha: 'head' } } }), false);
});
