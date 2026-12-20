# Contributing

Bug reports and feature requests are welcome through
[GitHub Issues](https://github.com/LeonHorner/just-another-gym-app/issues).
Report security vulnerabilities privately as described in the
[security policy](SECURITY.md).

Pull requests are welcome for issues that maintainers have accepted. Comment on
the issue before starting larger work so the approach can be agreed first.

## Workflow

1. Create a branch from `main`, for example `feat/12-rest-timer` or
   `fix/34-superset-order`.
2. Make a focused change with tests and updated documentation.
3. Open a pull request with an English
   [Conventional Commit](https://www.conventionalcommits.org/) title, such as
   `feat(app): add rest timer`. The title becomes the squash commit and the
   release-note entry.
4. Reference related issues in the description; `Closes #12` closes an issue
   on merge.
5. The `ci` and `pr-title` checks must pass and all review conversations must
   be resolved. Pull requests are squash-merged.

Local setup and commands are described in [development](docs/development.md).

## Licensing of contributions

By contributing, you agree that:

1. your contribution is licensed under the [AGPL-3.0](LICENSE), and
2. you additionally grant the maintainer a non-exclusive, perpetual,
   worldwide, royalty-free license to distribute your contribution as part of
   builds of this app published through Apple's App Store and TestFlight under
   Apple's terms.

The second grant exists because the App Store's terms of use add restrictions
that the AGPL-3.0 alone does not permit for third-party code. It does not
change your rights to your own contribution.
