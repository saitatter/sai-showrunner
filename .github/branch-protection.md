# Branch protection

Protect `main` in the GitHub repository settings:

- Require a pull request, an up-to-date branch and resolved conversations.
- Require linear history. Rebase independent commits; squash one logical change.
- Restrict direct pushes to `main`, except for an authorized release commit and tag.
- Require these status checks:
  - `test-windows`
  - `scripts-ubuntu`
  - `release-dry-run`

`test-windows` succeeds only when `flutter-verify`, `windows-build` and
`windows-integration` all succeed. Publishing is a separate manual workflow; see the
[versioning policy](../docs/versioning-policy.md).
