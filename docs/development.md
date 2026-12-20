# Development

Run `make setup` once, then:

| Command | Does |
| --- | --- |
| `make check` | Everything `make lint` and `make test` do. Run it before reporting a change done |
| `make lint` | Type-checks the XSH code and checks the OpenTofu formatting |
| `make test` | Type-checks and tests the XSH code |
| `make clean` | Removes the links in `.tools`. `make setup` restores them from the cache |
| `make infra-plan` | Previews infrastructure changes and saves the plan; changes nothing in Google Cloud |
| `make infra-apply` | Shows the plan saved by `infra-plan`, asks, then applies exactly that |

Only the `infra` commands and the first `make setup` use the network. The tests keep their temporary files in `~/.s/boxes`, because tmux needs short socket paths.

The `lint` and `test` workflows run the same commands. GitHub does not run hosted jobs for this account's private repositories, so a failed job there may never have started. Record a local `make check` in the pull request, on Linux as well as macOS.
