# The calculator as a local service

This page is for the person who installs the [calculator](M5.md), starts it and keeps it up to date. The service is made for a single user on a computer that this user trusts. It is not ready for a shared computer or a network. The [last section](#before-a-public-trial) lists what a public trial needs beyond it.

## Requirements

| | Needed | On the test computer |
|---|---|---|
| Julia | 1.12 | 1.12.1, Windows 11, 8 cores |
| Files | A clone of the repository, because the calculator is not part of an installation with `Pkg.add` | |
| Disk | About 0.5 GB for packages and compiled files | |
| Memory | About 0.4 GB for the service and up to 1 GB for each calculation process, more for very long formulas | 0.4 GB, and 0.6 to 0.7 GB for each waiting process. After all 17 examples 1 GB each. |
| Browser | One that displays MathML. WebGL is useful and not required. | Chrome 159 and Edge 159 |
| Internet | For the installation only | |
| First installation | | About seven minutes of compiling, in addition to the download |
| Later starts | | The page opens after 2 seconds and can calculate after 6. |
| One calculation | At most 60 seconds, unless you change the limit | Each of the 17 examples took less than 3 seconds. |

## Install

Choose a commit and keep its number. Run the commands in the folder of the clone.

```sh
git checkout COMMIT
julia --startup-file=no --project=web -e "using Pkg; Pkg.instantiate()"
```

The second command downloads the versions in `web/Manifest.toml` and compiles them. Then check the installation. The first command below tests requests, results and saved files. The second one starts the real service and takes longer. Avoid other heavy work at the same time, because some of its tests expect a result within seconds. On the test computer it passed with four processor threads and failed with two.

```sh
julia --startup-file=no --project=web web/test/runtests.jl requests replay
julia --startup-file=no --project=web web/test/runtests.jl service limits
```

## Start and stop

```sh
julia --startup-file=no --project=web web/serve.jl --open
```

The terminal says when the page can be opened and when the processes are ready. Keep it open. Ctrl+C ends the service with all its processes and forgets all results. The [options](M5.md#run-it) set the port, the number of processes and the limits of time and memory.

| Question | Answer |
|---|---|
| Is it running? | <http://127.0.0.1:8722/api/info> shows `"state":"ready"` with the limits and the number of waiting calculations. `starting` means that the processes are still loading. |
| The port is in use | The command ends with the code 2 and says so. Another calculator may still run. Close it, or choose another port with `--port=8723`. |
| How many processes? | One for each calculation that should run at the same time. Two are the default. More of them help only if the computer has the memory and the cores. |
| A calculation takes too long | The service ends its process and starts a new one. The other pages go on. |

## Without the internet

After the installation neither the service nor the page opens a connection to another computer. The fonts and the scripts are part of the repository. The calculation processes start with `JULIA_PKG_OFFLINE=true`. To install on a computer without internet, copy the folder of the repository and the folders `packages`, `artifacts` and `registries` of a Julia depot from a computer with the same operating system and processor architecture. Then run the [installation](#install) as usual. On the test computer an empty depot with these three folders was enough. A second computer was not tried.

## What is stored

The service stores nothing in files. Requests and results stay in the memory of the service, for an hour after their last use and at most 12 for each page. They are gone when the page is closed or the service ends. The service writes no log about requests. Save the [archive](M5.md#saved-results) of every calculation that you want to keep. There is nothing to back up.

## Update and go back

1. End the service.
2. Check out the new commit and repeat the [installation](#install) with its tests.
3. Start the service, and repeat a saved calculation.

   ```sh
   julia --startup-file=no --project=web web/replay.jl FILE
   ```

   It should report `REPRODUCED`. The line about the program names the versions and source files that have changed. This is no difference of the results.
4. To go back, check out the old commit and run `Pkg.instantiate()` again. The manifest in the old commit restores the old versions. Archives of a newer version may use a newer file format, which an older program refuses.

## What the service protects, and what not

The service assumes a single user who trusts the computer with all its accounts and programs. The first four points reduce mistakes and unwanted requests. They do not make the service safe on a shared or untrusted computer.

- It listens on 127.0.0.1 only, so other computers cannot connect to it directly. It refuses requests that name another host, and those that a browser marks as sent by another web page. A link may open the page.
- A request is read as data. No formula becomes Julia code.
- Each page gets a random key, and the service hands out a result only to a request with its key.
- Time, memory, the length of a request and the number of waiting calculations are limited.
- **Other accounts and programs on the same computer** can connect to the service, calculate and use up its limits. The key separates pages and not people. An administrator, or a program with the rights of your account, can read the memory of the service and of the browser, and with it your requests and results.
- **There is no login and no encryption.** This is acceptable only under the assumption above. Do not use the service on a shared computer or on one that you do not trust, even if nothing leaves the computer.
- **The calculation processes have the rights of your account.** They open no connection and write no file, but the operating system does not enforce this.

Do not forward the port to a network, and do not put the service behind a public web server. It is not made for strangers.

## Before a public trial

The next milestone is a restricted trial on a server. This table compares what exists with what such a trial needs. Hosting, quotas, the time for which results are kept and the budget are not decided.

| Topic | Now | Needed for a trial |
|---|---|---|
| Access | 127.0.0.1, and only the host names `127.0.0.1` and `localhost` | A web server with encryption in front, a setting for the allowed host name, and a way to admit the participants |
| Isolation | Separate processes with limits for time and memory, checked by the program itself | Limits of the operating system: no network, no files, no rights, fixed memory and processor time for each process |
| Quotas | 4 unfinished calculations for each page, 16 waiting ones in total, 64 pages. A visitor can open several pages. | Limits for each visitor, measured with realistic use |
| Retention | One hour in memory. A restart forgets everything. | A decision about the time, and a text that tells the visitors |
| Downloads | Files are made on request and expire with the result | The same rule on the server, tested after the expiry |
| Recovery | A process that fails is replaced. Nothing restarts the service itself. | Supervision, a restart after a failure and a test of it |
| Observation | `/api/info` and the terminal. No log. | Counters for load and errors that contain no request |
| Accessibility | Keyboard, narrow windows and captions are tested in a browser without a window | A test with a screen reader, other browsers and touch screens |
| Load and cost | One visitor on one computer, as in the table above | Measurements on the chosen server |
| Law and contact | No licence, no privacy text, no contact | Decisions of the authors |

Before the service is announced, the [three worked examples](M5.md#three-worked-examples) have to be repeated on the server by somebody who sees it for the first time.
