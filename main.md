---
title: Bazel Spotlight
author: Mathias Laurin
center: false
date: 2026-05-21
---

## Summary

* Motivation
* What a developer runs
* Bazel basics
* Packaging walkthrough & ownership
* Troubleshooting & inspection
* Status & next steps

## Motivation

### Packaging CheckMK

```plantuml
' Simple component diagram showing sources, per-language build tools, central build/package, and matrix outputs

scale 0.80
skinparam componentStyle rectangle
skinparam shadowing false
left to right direction
skinparam component {
    BackgroundColor #f5f5f5
    BorderColor #aaaaaa
    FontSize 18
}
skinparam package {
    BackgroundColor #ffffff
    BorderColor #2196a8
    FontSize 18
}
skinparam cloud {
    BackgroundColor #d8edf4
    BorderColor #2196a8
    FontSize 18
}
skinparam interface {
    BackgroundColor #f5f5f5
    BorderColor #aaaaaa
    FontSize 18
}
skinparam ArrowColor #555555

package "Third-party dependencies" as TPD {
  [Perl]
  [C]
  [Go]
  [Erlang]
}

package "Source Code" as SRC {
  [Python\n(uv)] as Py
  [C++\n(gcc)] as CPP
  [Rust\n(rustc)] as RS
  [Javascript\n(pnpm)] as JS
}

cloud "Build & Package" as CI

package "Distros" as D {
  [AlmaLinux]
  [CentOS]
  [Debian]
  [SLES]
  [Ubuntu]
  [Docker image] as DockerImg
}

() "Each" as ed

package "Editions" {
[Community]
[Cloud]
[Pro]
[Ultimate]
[UltimateMT]
}

' Flows from sources to CI to Build to Package
Py --> CI
CPP --> CI
RS --> CI
JS --> CI
TPD --> CI

CI --> AlmaLinux
CI --> CentOS
CI --> Debian
CI --> SLES
CI --> Ubuntu
CI --> DockerImg

D --> ed
CentOS -[hidden]-> Community
ed --> Community
ed --> Cloud
ed --> Pro
ed --> Ultimate
ed --> UltimateMT
```


### Why not use make?

```bash
$ make -C tests/ test-mypy
```

```plantuml
skinparam participant {
    BackgroundColor #f5f5f5
    BorderColor #aaaaaa
}
skinparam actor {
    BackgroundColor #d8edf4
    BorderColor #2196a8
}
skinparam ArrowColor #555555
skinparam SequenceLifeLineBorderColor #aaaaaa

actor Dev as d
participant "tests/Makefile" as tm
participant "scripts/find-python-files" as sfp
participant "scripts/run-mypy" as srm
participant Makefile as m
participant "scripts/run-pipenv" as srp
participant pipenv
participant mypy

d -> tm: make -C tests/ test-mypy
tm -> sfp
tm -> srm
srm -> m: make .venv
m -> m: Pipfile.lock (flock, stamping, ...)
m -> srp
srp -> m: make .venv
m -> pipenv
m -> mypy
```

::::: {.fragment}

::: {.callout-info}
💡 Make was created in 1976.  It is primarily a build system for C, but it is
neither a generic build system nor a script runner.
:::

:::::


### Make vs. Bazel

|               | **Make**                 | **Bazel**                  |
|---------------|--------------------------|----------------------------|
| Build model   | file/timestamp rules     | declarative, explicit I/O  |
| Correctness   | fragile                  | hermetic, deterministic    |
| Caching       | timestamp, local         | content-hash, remote       |
| Extensibility | shell (unstructured)     | Starlark (structured)      |
| Scale         | small projects           | large monorepos            |


::: {.callout-seealso}
* "Build systems: Bazel vs Make" (2018) — [nalys-taas-projects.gitlab.io/...](https://nalys-taas-projects.gitlab.io/internal/taas_blog/post/bazel_vs_make/)
* "Build systems à la carte" (2018) — [DOI: 10.1145/3236774](https://doi.org/10.1145/3236774)
:::

## What a developer runs


### Bazel build

#### Uniform interface across programming languages

Python wheel
```bash
$ bazel build //packages/cmk-crypto:wheel
Target //packages/cmk-crypto:wheel up-to-date:
  bazel-bin/packages/cmk-crypto/cmk_crypto-1.1.0-py3-none-any.whl
```
```bash
$ unzip -l bazel-bin/packages/cmk-crypto/cmk_crypto-1.1.0-py3-none-any.whl | wc -l
21
```

Rust binary
```bash
$ bazel build //packages/check-cert
Target //packages/check-cert:check-cert up-to-date:
  bazel-bin/packages/check-cert/check-cert
```

```bash
$ file bazel-bin/packages/check-cert/check-cert
bazel-bin/packages/check-cert/check-cert: ELF 64-bit LSB pie executable, x86-64, version 1 (SYSV), 
   dynamically linked, interpreter /lib64/ld-linux-x86-64.so.2, BuildID[sha1]=2ec32f4cbc0fd50f22e969b205f5fdb53827345a,
   for GNU/Linux 3.2.0, with debug_info, not stripped
```


### Bazel build

#### Uniform interface for cross compilation as well

Statically linked Rust binary, compiled for aarch64

```bash
$ bazel build //packages/mk-sql:mk-sql-musl-aarch64
Target //packages/mk-sql:mk-sql-musl-aarch64 up-to-date:
  bazel-bin/packages/mk-sql/mk-sql-musl-aarch64
```
```bash
$ file bazel-bin/packages/mk-sql/mk-sql-musl-aarch64
bazel-bin/packages/mk-sql/mk-sql-musl-aarch64: ELF 64-bit LSB executable, ARM aarch64,
                   version 1 (SYSV), statically linked, with debug_info, not stripped
```


### Bazel run

::: {.columns totalwidth="50%"}
:::: {.column}
:::::: {.callout-info}
`bazel build`:
  ~ **Builds** the output binaries.
::::::
::::
:::: {.column}
:::::: {.callout-info}
`bazel run`:
  ~ Builds and **runs** output binaries.
::::::
::::
:::: {.column}
::::
:::

::: {.fragment}
#### 📝 Example 1:  Hello world

```python
load("@bazel_skylib//rules:write_file.bzl", "write_file")

write_file(
    name = "hello",
    out = "hello.sh",
    content = [
        "#!/bin/sh",
        'echo "hello world!"',
    ],
    is_executable = True,
)

sh_binary(
    name = "run_hello",
    srcs = [":hello"],
)
```

:::
::: {.fragment}

```bash
$ bazel build :run_hello
Target //:run_hello up-to-date:
  bazel-bin/hello.sh
  bazel-bin/run_hello
```

```bash
$ cat bazel-bin/run_hello
#!/bin/sh
echo "hello world!"
```

:::
::: {.fragment}

```bash
$ bazel run :run_hello
Target //:run_hello up-to-date:
  bazel-bin/hello.sh
  bazel-bin/run_hello
hello world!
```

:::


### Bazel run

::: {.columns totalwidth="50%"}
:::: {.column}
:::::: {.callout-info}
`bazel build`:
  ~ **Builds** the output binaries.
::::::
::::
:::: {.column}
:::::: {.callout-info}
`bazel run`:
  ~ Builds and **runs** output binaries.
::::::
::::
:::: {.column}
::::
:::

#### 📝 Example 2:  Formatting

* `bazel run //:format <PATH>` to format the code in `<PATH>`


### Bazel test

:::::: {.callout-info}
`bazel build`:
  ~ **Builds** the output binaries.
::::::

:::::: {.callout-info}
`bazel run`:
  ~ Builds and **runs** output binaries.
::::::

:::::: {.callout-info}
`bazel test`:
  ~ Builds and calls a **test runner**.
::::::


### Bazel test {data-auto-animate=""}

#### `BUILD` file

```python
load("@aspect_rules_py//py:defs.bzl", "py_test")

# Adapted from `tests/unit/cmk/gui/visuals/BUILD`.
py_test(
    name = "visuals",
    srcs = glob(["**/*.py"]),
    pytest_main = True,  # generates test runner
    deps = [
        "//:pyproject-toml",
        # <snip>
    ],
)
```

::: {.fragment}

#### Inspect targets

```bash
$ bazel query //tests/unit/cmk/gui/visuals:all
//tests/unit/cmk/gui/visuals:visuals
//tests/unit/cmk/gui/visuals:visuals.find_main
//tests/unit/cmk/gui/visuals:visuals.pytest_main
//tests/unit/cmk/gui/visuals:visuals.pytest_main_template
//tests/unit/cmk/gui/visuals:visuals.venv
```

:::


### Bazel test {data-auto-animate=""}

#### Inspect targets

```bash
$ bazel query //tests/unit/cmk/gui/visuals:all
//tests/unit/cmk/gui/visuals:visuals
//tests/unit/cmk/gui/visuals:visuals.find_main
//tests/unit/cmk/gui/visuals:visuals.pytest_main
//tests/unit/cmk/gui/visuals:visuals.pytest_main_template
//tests/unit/cmk/gui/visuals:visuals.venv
```

#### Inspect the test runner

```bash
$ bazel build //tests/unit/cmk/gui/visuals:visuals.pytest_main
Target //tests/unit/cmk/gui/visuals:visuals.pytest_main up-to-date:
  bazel-bin/tests/unit/cmk/gui/visuals/visuals.pytest_main.py
$ wc -l bazel-bin/tests/unit/cmk/gui/visuals/visuals.pytest_main.py
135 bazel-bin/tests/unit/cmk/gui/visuals/visuals.pytest_main.py
```

::: {.fragment}

Test runner:  **87** lines of Python + license and comments.  No magic! 🪄

* set up coverage & sharding  
  → `import coverage`; `from pytest_shard import ShardPlugin`
* set up junit xml output  
  → `junit_xml_out = os.environ.get("XML_OUTPUT_FILE")`
* add test filters (by forwarding args to `pytest -k`)
* call `pytest` programmatically  
  → `exit_code = pytest.main(args, plugins=plugins)`
* teardown & exit code handling

:::


### Bazel test

#### Filter tests

```bash
$ bazel test --test_arg="-k" --test_arg="list_infos" //tests/unit/...
...
$ bazel test --test_filter="list_infos" //tests/unit/...
...
```

`--test_arg` and `--test_filter` are forwarded to `pytest`.

The example here is roughly equivalent to

```bash
$ pytest -k "list_infos" tests/unit
```

::: {.callout-seealso}
Test encyclopedia: [bazel.build/reference/test-encyclopedia](https://bazel.build/reference/test-encyclopedia)
:::

### Bazel lint

::: {.callout-warning}
⚠️ **Warning:** Not a Bazel command
:::

`bazel lint` is an extension from the open-source Aspect CLI ([aspect.build](https://aspect.build/)).

In short, `bazel lint //...` with our current configuration,
```yaml
---
# .aspect/cli/config.yaml
lint:
  quiet: true
  aspects:
    - //bazel/tools:aspects.bzl%astrein
    - //bazel/tools:aspects.bzl%bandit
    - //bazel/tools:aspects.bzl%clang_tidy
    - //bazel/tools:aspects.bzl%groovy
    # ...
    - //bazel/tools:aspects.bzl%python_extension_checker
```
is syntactic sugar for
```bash
$ bazel build \
    --aspects //bazel/tools:aspects.bzl%astrein \
    --aspects //bazel/tools:aspects.bzl%bandit \
    --aspects //bazel/tools:aspects.bzl%clang_tidy \
    --aspects //bazel/tools:aspects.bzl%groovy \
    # ...
    --aspects //bazel/tools:aspects.bzl%python_extension_checker \
    //...
```


### Bazel lint

::: {.callout-warning}
⚠️ **Warning:** Not a Bazel command
:::

#### Autofix

::: {.callout-info}
💡 `bazel lint --fix //...` lets the linters fix issues in the repo.
:::

With `ruff` for example, `bazel lint --fix //...` calls `ruff check --fix ...`.

::: {.callout-seealso}
* Aspect CLI: [docs.aspect.build/cli/overview](https://docs.aspect.build/cli/overview)
* Rules lint: [github.com/aspect-build/rules_lint](https://github.com/aspect-build/rules_lint)
:::

### Bazel lint

#### Aspect CLI status

 * We're using a **legacy version** of the Aspect CLI.
 * Updating to the newer version will change the API from  
 `bazel lint //...` to `aspect lint //...`, thus clarifying which
 command  
 is from Bazel and which is not.
 * Updating to the newer version will let us implement  
 `aspect format ...` and more syntactic sugar around Bazel commands.


### Edition and license flag

::: {.columns}
:::: {.column width="50%"}

```plantuml
skinparam class {
    BackgroundColor #f5f5f5
    BorderColor #aaaaaa
}
skinparam ArrowColor #2196a8
hide empty members
hide circle

package GitHub {
    class base|gui << core libraries >> #d8edf4
    class Community
}
class Pro
class Ultimate
class Cloud
class "Ultimate MT" as UltimateMT

"base|gui" <|-- Community
"base|gui" <|-- Pro
Pro <|-- Ultimate
Ultimate <|-- Cloud
Ultimate <|-- UltimateMT
```

::::
:::: {.column}

::::: {.r-stack}

:::::: {.fragment .fade-out data-fragment-index=1}

#### Repo handling

The public GitHub repo does not include non-free code.

A repo-type flag, `//:gpl_repo` or `//:gpl+nonfree_repo`,

  * detected automatically,
  * gates non-free sources and dependencies via `select()`.

```python
py_library(
    name = "composition",
    srcs = glob(
        include = ["composition/**/*.py"],
        exclude = ["composition/**/nonfree/**"],
    ) + select({
        "//:gpl+nonfree_repo": glob(
            include = ["composition/**/nonfree/**/*.py"],
            allow_empty = True,
        ),
        "//:gpl_repo": [],
    }),
    deps = [
        # <snip>
    ] + select({
        "//:gpl+nonfree_repo": [
            # <snip>
            "//non-free/tests/testlib/system/cloud",
        ],
        "//:gpl_repo": [],
    }),
)
```

::::::

:::::: {.fragment .fade-in data-fragment-index=1}

#### Edition handling

Pass `--cmk_edition=<edition>` to select which edition to build.

```bash
$ bazel build --cmk_edition=community //cmk:whl
Target //cmk:whl up-to-date:
  bazel-bin/cmk/checkmk-1+community-py3-none-any.whl
$ bazel build --cmk_edition=pro //cmk:wheel
Target //cmk:whl up-to-date:
  bazel-bin/cmk/checkmk-1+pro-py3-none-any.whl
```

::::::

:::::

::::
:::

## Bazel basics


### `BUILD` files

**`BUILD` files** declare targets, dependencies, and source files using existing rules.

#### 📝 Example

```python
load("@aspect_rules_py//py:defs.bzl", "py_library")  # ← same functionality as Python imports

py_library(  # ← purely declarative syntax in BUILD files
    name = "my_name",  # ← name visible from the CLI `bazel build :my_name`
    ...,
)
```

#### Scope

`BUILD` files are local to a package---define package boundary.

::: {.callout-seealso}
`BUILD` style guide: [bazel.build/build/style-guide](https://bazel.build/build/style-guide)
:::

### `.bzl` files

**.bzl files** create custom rules, macros, and reusable logic using Starlark code---a Python dialect.

#### Scope
`.bzl` files are shared across packages.

::: {.callout-seealso}
* Starlark language: [bazel.build/rules/language](https://bazel.build/rules/language)
* Build API: [bazel.build/rules/lib](https://bazel.build/rules/lib/overview)
* Rules: [bazel.build/extending/rules](https://bazel.build/extending/rules)
* Macros: [bazel.build/extending/macros](https://bazel.build/extending/macros)
:::


### Package (simplified)

```
.
├── MODULE.bazel  # marks the root of the repository
├── BUILD         # every BUILD file creates a new package
├── cmk/
│   ├── BUILD
│   ├── base/
│   │   └── BUILD
│   └── gui/
│       ├── BUILD
│       └── feature/
│           ├── BUILD
│           └── __init__.py
└── pyproject.toml
```

::: {.callout-info}
💡 `glob()` never crosses package boundary.
:::

```bash
$ bazel build //cmk/gui/feature:my-feature
```

```plantuml
skinparam componentStyle rectangle
skinparam shadowing false
skinparam component {
    BackgroundColor #f5f5f5
    BorderColor #aaaaaa
    FontSize 14
}
skinparam note {
    BackgroundColor White
    BorderColor #aaaaaa
    FontSize 13
}

together {
    [bazel build] as CMD
    [//] as REPO
    [cmk/gui/feature] as PKG
    [:] as PKGB
    [my-feature] as TG
}

CMD -[hidden]r-> REPO
REPO -[hidden]r-> PKG
PKG -[hidden]r-> PKGB
PKGB -[hidden]r-> TG

note bottom of CMD: the command
note bottom of REPO: repo root
note bottom of PKG: the package\n(path in first approximation)
note bottom of PKGB: package\nboundary
note bottom of TG: target, defined\nin the BUILD file
```


### Package

A few more words for completeness.

* `//` is short for `@//` where `@` is an unnamed repository, or the current repo.
* `@aspect_rules_py//` refers to an external repository.
* `@@aspect_rules_py//` is the canonical name of an external repository.
* `//cmk/gui/my/feature` is not strictly identical to the path as the package name may be generated.

In practice, you should only need `@external_repo_name//` to `load()` rules.


### Runfiles

::: {.callout-info}
💡 Think of runfiles as a **view** on the filesystem.
:::

```
.
├── MODULE.bazel
├── BUILD
├── cmk
│   ├── BUILD
│   ├── __init__.py
│   ├── base
│   │   ├── BUILD  # ←
│   │   ├── __init__.py
│   │   └── backend.py
│   └── gui
│       ├── BUILD
│       ├── __init__.py
│       └── app.py
└── pyproject.toml
```

Symlinks to the files declared in the target and its dependencies.

```
.cache/bazel/_bazel_$USER/<workspace_hash>/execroot/<main_repo_name>/bazel-out/<configuration>/bin/<path/to/lib>.runfiles/
└── cmk
    ├── __init__.py
    └── base
        ├── __init__.py
        └── backend.py
```

* First layer of isolation.
* Ensure the files declared in the targets are accessible, including generated files.
* Ensure presence of internal and external dependencies.


### Sandboxing

Implements **process** isolation.

* Isolates processes from each other, or from resources in the host.
* Uses namespaces (user, mount, PID, network) and `chroot` on Linux (containers).
* Can be disabled entirely, or loosened to allow networking, for example.

#### Difference to runfiles

* runfiles define *what* data an executable can see and run.
* sandboxing restricts permissions while it builds.

::: {.callout-seealso}
* Runfiles: [bazel.build/rules/lib/builtins/runfiles](https://bazel.build/rules/lib/builtins/runfiles)
* Sandboxing: [bazel.build/docs/sandboxing](https://bazel.build/docs/sandboxing)
:::

## Packaging walkthrough & ownership


### From source to deb/rpm

::: {.columns}
:::: {.column width="60%"}

```plantuml
skinparam defaultFontSize 13
skinparam swimlaneBorderColor #2196a8
skinparam activityBorderColor #aaaaaa
skinparam activityBackgroundColor #ffffff
skinparam activityBarColor #2196a8
skinparam activityStartColor #2196a8
skinparam activityEndColor #2196a8
skinparam ArrowColor #555555
skinparam padding 2

|#d8edf4|Product|
start
:create **foo.py**;
:declare **py_library**\nin BUILD file;
:include **py_library**\nin **py_wheel** rule;

|#f5f5f5|Packaging|
:input wheel into\n**package_wheel** rule;
:extract wheel & Python files\nadd to **pkg_tar**;

fork
  :compress (zstd)\npack **.deb**;
fork again
  :pack **.rpm**;
end fork

stop
```

::::
:::: {.column}

::::: {.fragment}
#### Ownership: Product developers

 * Product `BUILD` files, ensure targets build locally and in the CI.
 * High-level structure of the product.
 * Tooling configuration (linters, tests runners, ...).

:::::
::::: {.fragment}
#### Ownership: Infra developers

 * Bazel roadmap.
 * Build infrastructure (Jenkins, kubernetes, build nodes).
 * Maintenance of checkmk-specific rules and macro.
 * Packaging edition-specific distributions (`.deb`, ...).

:::::
::::: {.fragment}
#### Ownership: Shared

 * Tooling integration into Bazel.
 * Third-party dependencies, including rules and toolchains.
 * DevEx topics.

📚 [Separation of upstream development and packaging (google docs)](https://docs.google.com/document/d/1qTkevom3WPbMTTfCqHHyk7CU3yTXE_EsraLmHIXK634/edit?tab=t.0#heading=h.kbcx3rpyu15o)
:::::

::::
:::


## Troubleshooting & inspection

### Bazel phases

Loading phase:
  ~ Execute `BUILD` files to create packages.
  ~ Execute macros and evaluates `glob()`.
  ~ Results of this phase is a **target graph**.
  ~ 📝 Target
    ```
    //package:target
    ```

Analysis phase:
  ~ Process the target graph.
  ~ Apply configuration fragments: platforms, transitions, toolchains, per-rule configuration.
  ~ The action graph determines the order of actions.
  ~ Results of this phase is the **action graph**.
  ~ 📝 Action
    ```
    [
      gcc, -std=c11, -Wall, -Wextra, -O2,
      -I/usr/include, -L/usr/lib, -lc,
      main.c, -o, my_program
    ]
    ```

Execution phase:
  ~ Executes the actions in the action graph.
  ~ Actions invoke executables (compilers, scripts).
  ~ Results of this phase are the **build artifacts**.


### Troubleshooting and inspection tools

#### Loading phase, the target graph

```bash
$ bazel query <query>
```

#### Analysis phase, configured graph

📝 The configured graph is **what** is getting built:  Targets after platform, select, toolchain resolution.

```bash
$ bazel cquery <query>
```

#### Analysis phase, action graph

📝 The action graph is **how** to build:  The exact environment necessary to build the artifacts.

```bash
$ bazel aquery <query>
```

#### Execution phase

📝 The execution phase is where the actions are executed.  
🧑‍💻 Inspect build failures by reading the error output.

::: {.callout-seealso}
Bazel Query Reference: [bazel.build/query/language](https://bazel.build/query/language)
:::

## Status & next steps


### Status

* The full pipeline from source to distribution runs on Bazel.  
  ⇒ noticeable build time improvements.
* Unit tests, linters, and formatters use `bazel test`, `bazel lint`, and `bazel run
  //:format`, with the exception of Python type checking.  
  ⇒ simpler CI setup; new code and tests are picked up automatically.
* Consistent output format for tests and linters (JUnit and SARIF).  
  ⇒ improved reporting possibilities.


### Known tech debt

* Continue the removal of makefiles.
* Rework Python dependency handling.
* Introduce an artifact repository.
* Continue work to reach full hermeticity.
* Clarify the product/packaging separation in code.


### Long-term plan

* Read-only remote cache open to devs  
  ⇒ download _any_ existing artifacts instead of building them.
* Remote Bazel execution  
  ⇒ horizontal scaling in CI and less overhead in any job.
* Port the system tests to Bazel  
  ⇒ improved parallelization, caching, and scaling.


### Takeaways

**As a product developer:**

* Day-to-day interface: `bazel build`, `bazel test`, `bazel lint`, `bazel run //:format`---same commands everywhere.
* Your responsibility: own your `BUILD` files; keep targets correct locally and in CI.
* The payoff: sandboxing enforces correctness; caching makes it fast — for free, once the files are right.

::: {.callout-info}
Questions? Reach out on **[#dev-ci](https://tribe29.slack.com/archives/C01EA6ZBG58)**.
:::
