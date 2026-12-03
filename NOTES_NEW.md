# Keysight Fusion Engine exercise: notes

Build libobjc2 → tools-make → libs-base from source with **clang + libobjc2** (no gobjc, no distro GNUstep packages), run the libs-base test suite, and add one new passing unit test.

| | |
|---|---|
| Machine | Ubuntu 26.04, clang/lld 21.1.8 |
| libobjc2 | `master` at `v2.2-105-gd0b8a04` (pkg-config version 2.2.0, soname `libobjc.so.4.6`) |
| tools-make | 2.9.4 (`make-2_9_4-2-gf5ca397b`) |
| libs-base | 1.32.0, this fork at `9750aec79` + my commit |
| Install prefix | `/opt/gnustep` |
| New test | [`Tests/base/NSString/componentsSeparatedByCharactersInSet.m`](Tests/base/NSString/componentsSeparatedByCharactersInSet.m) |
| Test results | [`test-results/before-new-test/`](test-results/before-new-test/), [`test-results/after-new-test/`](test-results/after-new-test/) |

I used this repository's CI ([`.github/workflows/main.yml`](.github/workflows/main.yml)) and [`.github/scripts/dependencies.sh`](.github/scripts/dependencies.sh) as the reference for flags and dependencies. I didn't run the script; I followed its steps by hand.

## 1. Install location

Everything is installed under **`/opt/gnustep`**, a directory owned by my user, so `make install` needs no `sudo`. `/opt` is the conventional place for self-contained add-on software. Keeping the source builds there separates them clearly from libraries managed by the package manager in `/usr/lib`.

Nothing is written to `/etc` or `ld.so.conf`. Even tools-make's config file ends up in `/opt/gnustep/etc/GNUstep/GNUstep.conf`, because the prefix isn't `/`, `/usr` or `/usr/GNUstep` (tools-make `configure.ac:588-592`).

## 2. libobjc2 (Objective-C runtime)

```sh
cmake -B build -G Ninja \
  -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DGNUSTEP_INSTALL_TYPE=NONE \
  -DCMAKE_INSTALL_PREFIX=/opt/gnustep \
  -DTESTS=ON
ninja -C build && (cd build && ctest) && ninja -C build install
```

- `CMAKE_C_COMPILER` / `CMAKE_CXX_COMPILER`: choose clang explicitly. Otherwise CMake uses `cc`, which on this machine is GCC 15. libobjc2's `INSTALL` also asks for this.
- `GNUSTEP_INSTALL_TYPE=NONE` with `CMAKE_INSTALL_PREFIX`: install into my prefix instead of a GNUstep domain. This matches CI.
- `TESTS=ON`: build libobjc2's own tests so the runtime is checked before anything is built on top of it. **Result: 100% tests passed, 0 failed out of 204.**
- libobjc2 is built with CMake and Ninja; tools-make and libs-base use autoconf and GNU Make.

Checking the install:

```console
$ PKG_CONFIG_PATH=/opt/gnustep/lib/pkgconfig pkg-config --modversion libobjc
2.2.0
$ ls -l /opt/gnustep/lib/libobjc.so*
/opt/gnustep/lib/libobjc.so -> libobjc.so.4.6
$ git -C ~/repos/gnustep-deps/libobjc2 describe --tags
v2.2-105-gd0b8a04
```

## 3. tools-make (build system)

```sh
export PKG_CONFIG_PATH=/opt/gnustep/lib/pkgconfig
LD_LIBRARY_PATH=/opt/gnustep/lib CC=clang CXX=clang++ LDFLAGS=-fuse-ld=lld \
  ./configure --prefix=/opt/gnustep \
              --with-library-combo=ng-gnu-gnu \
              --with-runtime-abi=gnustep-2.2 \
              --with-libdir=lib
make && make install
```

- `PKG_CONFIG_PATH`: tools-make finds libobjc2 through `pkg-config libobjc`. Without this path it wouldn't see the copy in `/opt`.
- `--with-library-combo=ng-gnu-gnu`, `--with-runtime-abi=gnustep-2.2`: the "next generation" libobjc2 runtime with the newest ABI, the same as the CI clang job. ARC support is on by default for `ng`.
- `LDFLAGS=-fuse-ld=lld`: the gnustep-2.2 ABI needs `ld.gold` or `lld` rather than GNU `ld` (`main.yml`: *"gnustep-2.2 runtime requires ld.gold or lld"*). CI changes the system default linker with `update-alternatives`. I didn't want to touch system settings, so I pass lld through `LDFLAGS` instead. tools-make saves it in `config.make` (`LDFLAGS = -fuse-ld=lld`), so libs-base inherits it. `libgnustep-base.so` reports `Linker: Ubuntu LLD 21.1.8`.

### Problem: thread support detected as "no"

On the first configure, `objc has thread support` came out as **no**. `config.log` showed that the check's test program failed with `error while loading shared libraries: libobjc.so.4.6`.

- **Cause:** when libobjc2 is found through pkg-config, configure doesn't add its directory to `LD_LIBRARY_PATH` (tools-make `m4/gs_objc_runtime.m4:185-189`; the other branch, for GNUstep domains, does). The program compiled, but couldn't load the runtime from `/opt` when it ran.
- **Fix:** run configure again with `LD_LIBRARY_PATH=/opt/gnustep/lib`. The result is now `objc_threaded:=-lpthread` in `config.make`.

### gsenv helper

Every new shell needs the GNUstep environment (`GNUSTEP_MAKEFILES`, `PATH`, `LD_LIBRARY_PATH`), so I added an alias:

```sh
alias gsenv='export PKG_CONFIG_PATH=/opt/gnustep/lib/pkgconfig; . /opt/gnustep/share/GNUstep/Makefiles/GNUstep.sh'
```

## 4. libs-base (Foundation)

```sh
gsenv
./configure          # no flags: compiler, runtime, prefix and LDFLAGS all come from tools-make
make -j$(nproc) && make install
```

Checking that it's installed and linked against my libobjc2, not the GCC `libobjc4` that Ubuntu's clang package pulls in (it uses the same `libobjc.so.4` name):

```console
$ ls -l /opt/gnustep/lib | grep gnustep-base
libgnustep-base.so -> libgnustep-base.so.1.32
libgnustep-base.so.1.32 -> libgnustep-base.so.1.32.0
libgnustep-base.so.1.32.0
$ ldd /opt/gnustep/lib/libgnustep-base.so | grep objc
libobjc.so.4.6 => /opt/gnustep/lib/libobjc.so.4.6
```

configure found every optional feature (ffi, iconv, libxml2, libxslt, GnuTLS, Avahi, ICU, libcurl 8.18.0) except **libdispatch**. I didn't build it; `dependencies.sh` treats it as optional.

## 5. Running the test suite

```sh
make check
```

`make check` exits with `Error 1` whenever any test fails, so the error at the end of `make-check-output.txt` is expected.

**First run:**

```
  14679 Passed tests
     43 Dashed hopes
      3 Failed tests
      2 Skipped sets
      1 Failed set
```

- **1 failed set (GSTLS):** `[GSTLSCredentials selfSigned:]` runs the `certtool` program ([`Source/GSTLS.m:1135`](Source/GSTLS.m)), which comes from the `gnutls-bin` package. CI installs that package (`main.yml`, `APT_PACKAGES`), but libs-base's configure doesn't check for it, so the test fails instead of being skipped. Installing `gnutls-bin` fixed it (GSTLS: 7 passed). I didn't keep this run, since the before/after runs below are the useful comparison.
- **2 skipped sets:** `dispatch.m`, because there's no libdispatch. This is expected.
- **3 failed tests:** all NSURLSession tests that use a local HTTP server:
  - `portableDelegateTests.m:197` and `:202` (following a redirect)
  - `simpleTaskTests.m:1096` (transfers finishing before a timeout)

  They fail on every run here. Upstream CI passes on the same commit: CI run `47072413846`, job "Ubuntu x64 Clang gnustep-2.2", 14637 passed, 0 failed. CI builds inside an `ubuntu:24.04` container with **libcurl 8.5.0 built against GnuTLS** (`libcurl4-gnutls-dev`). I have **libcurl 8.18.0 built against OpenSSL** (`libcurl4-openssl-dev`). My guess is that the newer libcurl, or its TLS backend, behaves differently for redirects. I didn't investigate further, since it's not related to the exercise.

The pass and dashed-hope counts change slightly from run to run (for example 43 → 36 dashed hopes) because of these network-based NSURLSession tests.

## 6. New unit test: `-[NSString componentsSeparatedByCharactersInSet:]`

### Choosing what to test

I looked for NSString methods that libs-base implements in `Source/` but that no file under `Tests/base` mentions. `componentsSeparatedByCharactersInSet:` ([`Source/NSString.m:2663`](Source/NSString.m)) had no tests. It splits a string wherever any character from a set appears, and it has clear edge cases. The method name is from Apple's Foundation API; GNUstep re-implements it.

### How the test framework works

The framework is `gnustep-tests` from tools-make; it's documented in its `TestFramework/README`. In short:

- Each `.m` file is a small standalone program with its own `main()`. `gnustep-tests` compiles it, runs it and reads what it prints.
- A folder is only tested if it contains a `TestInfo` file. `Tests/base/NSString/` already had one.
- Checks are macros from `Testing.h`: `PASS`, `PASS_EQUAL`, `PASS_EXCEPTION`, `PASS_RUNS`. `START_SET`/`END_SET` group related checks, so an unexpected exception fails that set instead of crashing the whole file.
- Results go to `Tests/tests.sum` (one line per check) and `Tests/tests.log` (everything, including compiler output).
- `make check testobj=NSString/componentsSeparatedByCharactersInSet.m` runs one file against the build tree, which is quick when iterating.

### Approach

I didn't know Objective-C before this exercise. Using AI as a tutor, I learned enough of the language to read the implementation line by line: message syntax `[obj method: arg]`, `@"..."` string objects, `nil`, `NSRange`, and manual retain/release with autorelease pools. Then I worked out the expected results from the loop before writing each check.

### The 8 checks

| Input | Separators | Expected |
|---|---|---|
| `"a,b;c"` | `,;` | `("a", "b", "c")` |
| `"a,,b"` | `,;` | `("a", "", "b")` |
| `"a,;;,b"` | `,;` | `("a", "", "", "", "b")` |
| `",a;"` | `,;` | `("", "a", "")` |
| `"abc"` | `,;` | `("abc")` |
| `""` | `,;` | `("")`: one empty string, not an empty array |
| `"one two\tthree"` | whitespace set | `("one", "two", "three")` |
| `"a"` | `nil` | raises `NSInvalidArgumentException` |

### Results

```console
$ grep "componentsSeparatedByCharactersInSet.m:" test-results/after-new-test/tests.sum
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:22 ... splits on every character in the set
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:26 ... adjacent separators produce an empty component
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:30 ... adjacent separators produce an empty component
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:34 ... leading and trailing separators produce empty components
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:38 ... string without separators returns the whole string
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:42 ... empty string returns a single empty component
Passed test:     (2026-12-03 15:30:56.335 GMT+1)   componentsSeparatedByCharactersInSet.m:46 ... splits on a predefined character set (whitespace)
Passed test:     (2026-12-03 15:30:56.335 GMT+1)   componentsSeparatedByCharactersInSet.m:50 ... nil separator raises NSInvalidArgumentException
```

### Before and after (with `gnutls-bin` installed)

| | before-new-test | after-new-test |
|---|---|---|
| Passed tests | 14674 | 14681 |
| Dashed hopes | 36 | 36 |
| Failed tests | 3 | 3 |
| Skipped sets | 2 | 2 |

The failed and skipped lines are identical in both runs, so the new test introduced no regressions. The new test adds 8 passes. The net change is +7 because `uploadTaskTests.m`, another local-server NSURLSession test, passed one fewer check without failing.

```sh
tail -5 test-results/{before,after}-new-test/tests.sum                     # totals
grep -E "^(Failed|Skipped)" test-results/{before,after}-new-test/tests.sum # failures and skips
grep -c "componentsSeparatedByCharactersInSet.m:" test-results/after-new-test/tests.sum   # 8
```

## 7. Findings

In `componentsSeparatedByCharactersInSet:` ([`Source/NSString.m:2663-2699`](Source/NSString.m)):

- `count` is set to 0 but never increased, so `0 == count % 200` is always true. The temporary autorelease pool is therefore emptied on **every** loop iteration instead of every 200 (line 2692). The results are still correct; it's only extra work.
- The method returns its `NSMutableArray` although its return type is `NSArray` (`FIXME` at line 2697). A caller could change the returned array.

Gaps in the build documentation and CI:

- libobjc2's `INSTALL` says tests are built by default, but `option(TESTS ...)` in `CMakeLists.txt` defaults to OFF.
- `dependencies.sh` runs `git submodule update --init` for libobjc2, which has no submodules any more (robin-map is fetched by CMake). It also sets `PKG_CONFIG_PATH` without exporting it.
- tools-make only warns about GNU `ld` for the gnustep-2.0 ABI (`configure.ac:1423-1426`), even though gnustep-2.2 needs gold or lld too.
- `certtool` is needed at run time but configure doesn't check for it (see section 5).

## 8. What was challenging, and what I'd improve

**Challenging:**
- Following CI's recipe without changing system settings (lld through `LDFLAGS` instead of `update-alternatives`).
- The thread-support check that silently failed because of the custom prefix.
- Learning enough Objective-C to read and test real Foundation code.

**I'd improve:**
- Make the tools-make thread check set `LD_LIBRARY_PATH` in the pkg-config case, and warn about GNU `ld` for gnustep-2.2.
- Make libs-base configure (or the GSTLS test) check for `certtool` and skip with a clear message instead of failing the set.
- Investigate the NSURLSession redirect failures with libcurl 8.18 (OpenSSL), comparing with a GnuTLS-built libcurl.
- Fix the `count` bug above, and add tests for other NSString methods with no tests (`-stringByReplacingCharactersInRange:withString:`, `-paragraphRangeForRange:`).
