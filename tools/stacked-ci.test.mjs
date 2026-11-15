import {readFileSync} from 'node:fs';
import {describe, expect, it} from 'vitest';
import {parse} from 'yaml';

describe('CI for stacked pull requests', () => {
  for (const file of ['ci.yml', 'desktop-packages.yml']) {
    it(`${file} validates feature-base PRs without broadening push or release permissions`, () => {
      const workflow = parse(readFileSync(new URL(`../.github/workflows/${file}`, import.meta.url), 'utf8'));
      expect(workflow.on).toHaveProperty('pull_request');
      expect(workflow.on.pull_request.branches).toBeUndefined();
      expect(workflow.on.push.branches).toEqual(['main']);
      expect(workflow.permissions).toEqual({contents:'read'});
      expect(workflow.on).not.toHaveProperty('pull_request_target');
    });
  }
});
