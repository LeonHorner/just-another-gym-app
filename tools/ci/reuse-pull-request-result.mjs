// Decides whether a push to main needs its own platform jobs. It does not if the
// pull request already tested exactly this file state. Every doubt, including an
// API error, means that main runs all jobs. See docs/development.md.
import { appendFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

/** Name of the artifact with which a pull request run records what it tested. */
export const testedStateName = (parent, tree) => `tested-state-${parent}-${tree}`;

/**
 * @param commit sha, parent and tree of the pushed commit, its title, and the
 *   commit that main pointed to before the push
 * @param jobs job names with whether the changed files need the job
 * @param api returns the JSON answer for a path below the repository
 * @returns the run to reuse, or the reason why there is none
 */
export async function findReusableRun({ sha, parent, tree, title, before }, jobs, api) {
  const none = reason => ({ run: null, reason });
  if (before !== parent) return none('the push contains more than one commit');

  const number = /\(#(\d+)\)$/.exec(title)?.[1];
  if (!number) return none('the commit names no pull request');
  const pull = await api(`pulls/${number}`);
  if (!pull.merged || pull.merge_commit_sha !== sha) return none(`#${number} was not merged as this commit`);

  const runsOf = async (event, head) =>
    (await api(`actions/workflows/ci.yml/runs?event=${event}&head_sha=${head}&per_page=100`)).workflow_runs;
  const latest = runs => runs.toSorted((a, b) => b.run_number - a.run_number)[0];

  const run = latest(await runsOf('pull_request', pull.head.sha));
  if (run?.conclusion !== 'success') return none(`the last CI run of #${number} did not succeed`);

  // The parent is part of the name because it decided which files count as changed.
  const name = testedStateName(parent, tree);
  const { artifacts } = await api(`actions/runs/${run.id}/artifacts?name=${name}`);
  if (!artifacts.some(artifact => artifact.name === name)) return none(`#${number} was tested with another file state`);

  const results = (await api(`actions/runs/${run.id}/jobs?filter=latest&per_page=100`)).jobs;
  const succeeded = job => results.some(result => result.name === job && result.conclusion === 'success');
  const required = ['ci', ...Object.keys(jobs).filter(job => jobs[job])];
  const missing = required.filter(job => !succeeded(job));
  if (missing.length > 0) return none(`#${number} has no successful result for ${missing.join(', ')}`);

  // A job that the pull request skipped is only covered by the commit before it.
  const skipped = Object.keys(jobs).filter(job => !succeeded(job));
  if (skipped.length > 0 && latest(await runsOf('push', parent))?.conclusion !== 'success') {
    return none(`#${number} skipped ${skipped.join(', ')}, and the commit before it has no successful CI run`);
  }
  return { run, reason: `#${number} tested exactly this file state` };
}

async function main(env) {
  const api = async path => {
    const response = await fetch(`${env.GITHUB_API_URL}/repos/${env.GITHUB_REPOSITORY}/${path}`, {
      headers: { authorization: `Bearer ${env.GH_TOKEN}`, accept: 'application/vnd.github+json' },
      signal: AbortSignal.timeout(20_000),
    });
    if (!response.ok) throw new Error(`GitHub answered ${response.status} for ${path}`);
    return response.json();
  };
  const commit = { sha: env.GITHUB_SHA, parent: env.PARENT, tree: env.TREE, title: env.TITLE, before: env.BEFORE };
  const jobs = {
    'Core tests': env.CORE === 'true',
    'App build': env.APP === 'true',
    'Android build & tests': env.ANDROID === 'true',
  };
  let result;
  try {
    result = await findReusableRun(commit, jobs, api);
  } catch (error) {
    result = { run: null, reason: error.message };
  }
  const message = result.run
    ? `Platform jobs are not repeated: ${result.reason} (${result.run.html_url}).`
    : `All platform jobs run: ${result.reason}.`;
  console.log(message);
  appendFileSync(env.GITHUB_STEP_SUMMARY, `${message}\n`);
  appendFileSync(env.GITHUB_OUTPUT, `reused=${result.run !== null}\n`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main(process.env);
