import { readFile } from "node:fs/promises"
import { resolve } from "node:path"
import { describe, expect, it } from "vitest"
import { parse } from "yaml"

const repositoryRoot = resolve(import.meta.dirname, "..")
const workflowPath = resolve(repositoryRoot, ".github/workflows/release.yml")
const proofWorkflowPath = resolve(repositoryRoot, ".github/workflows/release-proof.yml")

describe("Windows release workflow", () => {
	it("packages unsigned Windows releases without certificate credentials", async () => {
		const workflow = await readFile(workflowPath, "utf8")

		expect(workflow).not.toContain("-SignWindowsBundle")
		expect(workflow).not.toContain("-RequireWindowsSignature")
		expect(workflow).not.toContain("SIGNING_CERTIFICATE")
		expect(workflow).toContain("Packaging unsigned Windows binaries")
	})

	it("builds the browser overlay and runs the updater proof before upload", async () => {
		const workflow = await readFile(workflowPath, "utf8")
		const overlayBuild = workflow.indexOf("run: yarn overlay:build")
		const packageStep = workflow.indexOf("name: Build and smoke-test Windows package")
		const uploadStep = workflow.indexOf("name: Upload Windows package")

		expect(overlayBuild).toBeGreaterThan(-1)
		expect(packageStep).toBeGreaterThan(overlayBuild)
		expect(workflow).toContain("running application/updater proofs.")
		expect(uploadStep).toBeGreaterThan(packageStep)
		expect(workflow.slice(packageStep, uploadStep)).toContain("package-flutter-windows.ps1")
	})

	it("provides a manual proof workflow on trusted main without publishing", async () => {
		const workflow = await readFile(proofWorkflowPath, "utf8")

		expect(workflow).toContain("workflow_dispatch:")
		expect(workflow).toContain("ref: main")
		expect(workflow).not.toContain("-SignWindowsBundle")
		expect(workflow).not.toContain("-RequireWindowsSignature")
		expect(workflow).not.toContain("SIGNING_CERTIFICATE")
		expect(workflow).toContain("package-flutter-windows.ps1")
		expect(workflow).toContain("actions/upload-artifact@v7")
		expect(workflow).not.toContain("gh release upload")
		expect(parse(workflow).jobs["windows-proof"].environment).toBe("release")
	})
})


describe("Manual release policy", () => {
  it("requires a trusted exact-commit proof or successful fresh CI before preparing a release", async () => {
    const release = parse(await readFile(workflowPath, "utf8"))
    expect(release.jobs.plan.permissions.actions).toBe("read")
    const proof = release.jobs.plan.steps.find(step => step.id === "ci")
    expect(proof.env.PLANNED_COMMIT).toBe("${{ steps.plan.outputs.commit }}")
    expect(proof.run).toContain("tools/release/ci-proof.mjs")
    expect(release.jobs.validate.if).toContain("needs.plan.outputs.ci_reuse != 'true'")
    expect(release.jobs.prepare.if).toContain("always()")
    expect(release.jobs.prepare.if).toContain("needs.plan.result == 'success'")
    expect(release.jobs.prepare.if).toContain("(needs.plan.outputs.ci_reuse == 'true' || needs.validate.result == 'success')")
  })
  it("packages after reused CI skips validation, but never after failed preparation or dry runs", async () => {
    const release = parse(await readFile(workflowPath, "utf8"))
    const condition = release.jobs["package-windows"].if
    // GitHub implicitly applies success() to job conditions without a status
    // function; a skipped transitive dependency then skips packaging as well.
    const hasStatusFunction = /\b(always|success|failure|cancelled)\s*\(/.test(condition)
    for (const [validation, preparation, dryRun, publish, expected] of [
      ["skipped", "success", false, "true", true],
      ["success", "success", false, "true", true],
      ["success", "failure", false, "true", false],
      ["skipped", "cancelled", false, "true", false],
      ["skipped", "skipped", false, "true", false],
      ["success", "success", true, "true", false],
      ["success", "success", false, "false", false],
    ]) {
      const needs = { plan: { result: "success", outputs: { publish } }, prepare: { result: preparation } }
      const implicitSuccess = [validation, preparation].every(result => result === "success")
      const evaluate = new Function("needs", "inputs", "always", `return (${condition})`)
      const runnable = (hasStatusFunction || implicitSuccess) && evaluate(needs, { dry_run: dryRun }, () => true)
      expect(runnable, `validate=${validation}, prepare=${preparation}, dryRun=${dryRun}, publish=${publish}`).toBe(expected)
    }
  })
  it("separates production startup from integration and requires both Windows gates", async () => {
    const ci = parse(await readFile(resolve(repositoryRoot, ".github/workflows/ci.yml"), "utf8"))
    const steps = ci.jobs["windows-build"].steps
    const build = steps.findIndex(step => step.name === "Build Flutter Windows")
    const startup = steps.findIndex(step => step.name === "Smoke Flutter Windows startup")
    expect(build).toBeGreaterThan(-1)
    expect(startup).toBeGreaterThan(build)
    expect(steps[startup].run).toContain("-Configuration Debug")
    expect(steps.some(step => step.name === "Run Flutter integration gate")).toBe(false)
    const updateSmoke = steps.find(step => step.name === "Smoke Flutter Windows updater classification")
    expect(updateSmoke.run).toContain("-Configuration Release -Scenario updates")
    expect(ci.jobs["windows-build"].strategy.matrix.configuration).toEqual(["debug", "release"])
    expect(ci.jobs["windows-integration"].strategy.matrix.suite).toEqual(["workflows", "visual"])
    const shards = ci.jobs["flutter-verify"].strategy.matrix.shard
    expect(shards).toEqual(shards.map((_, index) => index + 1))
    expect(ci.jobs["flutter-verify"].steps.some(step => step.run?.includes(`-TestShards ${shards.length}`))).toBe(true)
    for (const job of ["flutter-verify", "windows-build", "windows-integration"]) expect(ci.jobs[job].strategy["fail-fast"]).toBe(false)
    const parity = steps.find(step => step.run?.includes("-Stage Parity"))
    expect(parity.if).toBe("matrix.configuration == 'debug'")
    expect(steps.find(step => step.uses?.startsWith("actions/checkout")).with["fetch-depth"]).toBe(0)

    expect(ci.jobs["test-windows"].needs.sort()).toEqual(["flutter-verify", "windows-build", "windows-integration"])
    expect(ci.jobs["test-windows"].if).toContain("always()")
    const gate = ci.jobs["test-windows"].steps[0]
    expect(gate.env.BUILD_RESULT).toContain("needs.windows-build.result")
    expect(gate.env.INTEGRATION_RESULT).toContain("needs.windows-integration.result")
    expect(gate.env.FLUTTER_RESULT).toContain("needs.flutter-verify.result")
    expect(ci.jobs['flutter-verify'].steps.some(step => step.run?.includes('-Stage Flutter'))).toBe(true)
    expect(ci.jobs['windows-integration'].steps.some(step => step.run?.includes('-Stage Flutter'))).toBe(false)
    expect(gate.run).toContain('test "$BUILD_RESULT" = success && test "$INTEGRATION_RESULT" = success')
    const integrationSteps = ci.jobs["windows-integration"].steps
    expect(integrationSteps.find(step => step.name === "Run Flutter integration gate").run).toContain("-CaptureDirectory")
    expect(integrationSteps.map(step => step.run ?? "").join("\n")).not.toContain("capture-flutter-visual.ps1")
  })
  it("never publishes on pushes or PR merges and validates the planned commit", async () => {
    const workflow = parse(await readFile(workflowPath, "utf8"))
    expect(Object.keys(workflow.on)).toEqual(["workflow_dispatch"])
    expect(workflow.concurrency["cancel-in-progress"]).toBe(false)
    expect(workflow.permissions.contents).toBe("read")
    expect(workflow.jobs.validate.uses).toBe("./.github/workflows/ci.yml")
    expect(workflow.jobs.validate.with.ref).toContain("needs.plan.outputs.commit")
    expect(workflow.jobs.prepare.needs).toContain("validate")
    expect(workflow.jobs["package-windows"].needs).toContain("prepare")
    const steps = workflow.jobs.prepare.steps.map(step => step.run ?? "").join("\n")
    expect(steps).not.toContain("git push")
    expect(JSON.stringify(workflow)).not.toContain("RELEASE_TOKEN")
    expect(steps).toContain("--draft --latest=false")
    expect(workflow.jobs.plan.steps.find(step => step.id === "plan").run).toContain("--prepared")
  })
  it("isolates publish credentials and keeps prereleases and backfills out of Latest", async () => {
    const workflow = parse(await readFile(workflowPath, "utf8"))
    expect(workflow.on.workflow_dispatch.inputs).toHaveProperty("dry_run")
    expect(workflow.on.workflow_dispatch.inputs).toHaveProperty("backfill_version")
    const packaging = workflow.jobs["package-windows"]
    expect(packaging.environment).toBe("release")
    expect(workflow.jobs.plan.permissions.contents).toBe("read")
    expect(workflow.jobs.plan.steps.some(step => step.name === "Verify existing GitHub release for backfill")).toBe(false)
    const recovery = workflow.jobs.prepare.steps.find(step => step.name === "Verify existing GitHub release for backfill")
    expect(workflow.jobs.prepare.environment).toBe("release")
    expect(workflow.jobs.prepare.permissions.contents).toBe("write")
    expect(recovery.env.RELEASE_TAG).toBe("${{ needs.plan.outputs.tag }}")
    expect(recovery.env.GH_REPO).toBe("${{ github.repository }}")
    const upload = workflow.jobs.publish.steps.find(step => step.name === "Upload desktop assets and publish the complete release")
    expect(upload.run).toContain('if [ -z "$BACKFILL_VERSION" ]')
    expect(upload.run).toContain('--prerelease --latest=false')
    expect(upload.run.indexOf("gh release upload")).toBeLessThan(upload.run.indexOf("gh release edit"))
    expect(packaging.steps.find(step => step.name === "Upload Windows package").run).not.toContain("'release', 'edit'")
    expect(workflow.jobs.publish.needs).toEqual(['plan', 'prepare', 'package-windows', 'package-desktop'])
    expect(workflow.jobs.publish.if).toContain("needs.package-windows.result == 'success'")
    expect(workflow.jobs.publish.if).toContain("needs.package-desktop.result == 'success'")
    for (const job of Object.values(workflow.jobs)) {
      for (const step of job.steps ?? []) expect(step.run ?? "").not.toMatch(/\$\{\{\s*inputs\./)
    }
  })
  it("matches branch-protection checks and pins the same SDK in every workflow", async () => {
    const ci = parse(await readFile(resolve(repositoryRoot, ".github/workflows/ci.yml"), "utf8"))
    expect(Object.keys(ci.jobs).sort()).toEqual(["flutter-verify", "release-dry-run", "scripts-ubuntu", "test-windows", "windows-build", "windows-integration"])
    expect(ci.on).toHaveProperty("workflow_call")
    for (const name of ["ci", "nightly", "release", "release-proof"]) {
      const source = await readFile(resolve(repositoryRoot, `.github/workflows/${name}.yml`), "utf8")
      const workflow = parse(source)
      for (const job of Object.values(workflow.jobs)) {
        for (const step of job.steps ?? []) {
          if (step.uses?.startsWith("subosito/flutter-action")) expect(step.with["flutter-version"]).toBe("3.47.7")
        }
      }
      expect(source).not.toContain("semantic-release")
    }
  })
})

describe("Native desktop package publication", () => {
  it("formats complete notes after asset uploads and before publishing a fresh release", async () => {
    const workflow = parse(await readFile(workflowPath, 'utf8'));
    const publish = workflow.jobs.publish;
    expect(publish.permissions['pull-requests']).toBe('read');
    expect(publish.permissions.issues).toBe('read');
    const checkout = publish.steps.find(step => step.uses?.startsWith('actions/checkout'));
    expect(checkout.with.ref).toBe('${{ needs.plan.outputs.tag }}');
    const command = publish.steps.find(step => step.run?.includes('gh release edit')).run;
    expect(command.indexOf('node tools/release/notes.mjs')).toBeGreaterThan(command.indexOf('gh release upload'));
    expect(command.indexOf('node tools/release/notes.mjs')).toBeLessThan(command.indexOf('gh release edit'));
    expect(command.indexOf('node tools/release/notes.mjs')).toBeGreaterThan(command.indexOf('if [ -z "$BACKFILL_VERSION" ]'));
    expect(command).toContain('--include-draft --write');
    const manual = parse(await readFile(resolve(repositoryRoot,'.github/workflows/release-notes.yml'),'utf8'));
    expect(Object.keys(manual.on)).toEqual(['workflow_dispatch']);
    expect(manual.jobs.format.if).toBe("github.ref == 'refs/heads/main'");
    expect(JSON.stringify(manual)).not.toContain('--include-draft');
    expect(manual.on.workflow_dispatch.inputs.write.default).toBe(false);
  });
  it("covers Linux and both Mac architectures, with all package smoke gates before publication", async () => {
    const release = parse(await readFile(workflowPath, "utf8"))
    const proof = parse(await readFile(resolve(repositoryRoot, '.github/workflows/desktop-packages.yml'), 'utf8'))
    expect(proof.permissions.contents).toBe('read')
    expect(proof.concurrency).toBeUndefined()
    expect(proof.jobs.packages.concurrency.group).toContain('matrix.target')
    expect(proof.jobs.packages.concurrency['cancel-in-progress']).toBe(true)
    expect(proof.jobs.packages.strategy['fail-fast']).toBe(false)
    const packages = release.jobs['package-desktop']
    expect(packages.environment).toBe('release')
    expect(packages.strategy.matrix.include.map(row => row.target).sort()).toEqual(['linux-x64', 'macos-arm64', 'macos-x64'])
    // PRs and pushes prove Linux only; macOS is packaged and proven for each release.
    expect(proof.jobs.packages.strategy.matrix.include).toEqual(packages.strategy.matrix.include.filter(row => row.target === 'linux-x64'))
    expect(packages.steps.find(step => step.uses === './.github/actions/package-desktop').with['require-client']).toBe('true')
    expect(JSON.stringify(proof)).not.toContain('secrets.')
    const action = parse(await readFile(resolve(repositoryRoot, '.github/actions/package-desktop/action.yml'), 'utf8'))
    expect(action.runs.steps.filter(step => step.name?.startsWith('Verify installed and portable'))).toHaveLength(2)
    expect(action.runs.steps.find(step => step.uses?.startsWith('subosito/flutter-action')).with['flutter-version']).toBe('3.47.7')
    const publish = release.jobs.publish
    for (const windows of ['success', 'failure', 'cancelled', 'skipped']) {
      for (const desktop of ['success', 'failure', 'cancelled', 'skipped']) {
        const needs = {plan:{result:'success',outputs:{native_desktop:'true'}},prepare:{result:'success'},'package-windows':{result:windows},'package-desktop':{result:desktop}}
        // GitHub's hyphenated job identifiers use its expression member grammar.
        const condition = publish.if.replaceAll('needs.package-windows', "needs['package-windows']").replaceAll('needs.package-desktop', "needs['package-desktop']")
        const evaluate = new Function('needs', 'inputs', 'always', `return (${condition})`)
        expect(evaluate(needs, {dry_run:false,backfill_version:''}, () => true)).toBe(windows === 'success' && desktop === 'success')
      }
    }
    const condition = publish.if.replaceAll('needs.package-windows', "needs['package-windows']").replaceAll('needs.package-desktop', "needs['package-desktop']")
    const evaluate = new Function('needs', 'inputs', 'always', `return (${condition})`)
    const oldTag = {plan:{result:'success',outputs:{native_desktop:'false'}},prepare:{result:'success'},'package-windows':{result:'success'},'package-desktop':{result:'skipped'}}
    expect(evaluate(oldTag, {dry_run:false,backfill_version:'2.0.0'}, () => true)).toBe(true)
    expect(evaluate(oldTag, {dry_run:false,backfill_version:''}, () => true)).toBe(false)
    expect(evaluate(oldTag, {dry_run:true,backfill_version:'2.0.0'}, () => true)).toBe(false)
  })
})
