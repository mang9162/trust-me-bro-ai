# Twelve-Factor App

Source: Adam Wiggins, The Twelve-Factor App — https://12factor.net/

A service built this way runs the same in every environment and scales out by
adding processes.

## Check

| factor | the rule | a review flags |
|---|---|---|
| I. Codebase | one codebase in version control, many deploys | the same code copied between repos instead of shared |
| II. Dependencies | declare and isolate every dependency | relying on a tool or package the manifest doesn't list |
| III. Config | config lives in the environment | URLs, credentials or per-environment values written into the code |
| IV. Backing services | a database, queue or outside API is an attached resource | a backing service that can't be swapped by changing config |
| V. Build, release, run | keep build and run strictly apart | code or config changed on the running system |
| VI. Processes | the app runs as stateless processes | state kept in memory or on local disk between requests |
| VII. Port binding | the service exports itself on a port | depending on a web server injected at run time |
| VIII. Concurrency | scale out by running more processes | work that only scales by a bigger machine, or breaks with two copies running |
| IX. Disposability | start fast, shut down gracefully | work lost on shutdown; a job that isn't safe to run again |
| X. Dev/prod parity | keep development, staging and production alike | tests run against a different database or engine than production |
| XI. Logs | logs are an event stream | the app writing or rotating its own log files |
| XII. Admin processes | admin tasks run as one-off processes from the same code | migrations or data fixes run by hand outside the codebase |
