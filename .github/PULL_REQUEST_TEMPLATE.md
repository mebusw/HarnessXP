## What

<one paragraph: what does this PR change?>

## Why

<one paragraph: what problem does it solve?>

## How

<2-3 sentences: implementation approach. Be honest about tradeoffs.>

## Cross-repo impact

- [ ] touches `shared/`
- [ ] touches the state machine
- [ ] touches the cross-repo write boundary
- [ ] adds a new agent role
- [ ] adds a new script
- [ ] updates a doc
- [ ] none of the above

## Testing

- [ ] ran `bash -n` on every changed `.sh` file
- [ ] ran `bin/sanitize` (no business code or secrets)
- [ ] ran `bin/lint` (config still parses)
- [ ] updated relevant docs in `docs/`
- [ ] updated relevant examples in `examples/`

## Checklist

- [ ] I read [`CONTRIBUTING.md`](../CONTRIBUTING.md)
- [ ] I read [`docs/architecture.md`](../docs/architecture.md) and my
  change doesn't break the cross-repo write boundary
- [ ] I added a changeset entry to `CHANGELOG.md` under
  `## [Unreleased]`
