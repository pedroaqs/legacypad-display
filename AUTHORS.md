# Authors and acknowledgements

## Project authorship

- **Pedro AQS** — project creator and maintainer; defined the product goal,
  supplied and tested the physical hardware, directed design decisions, and
  validated the complete Mac-to-iPad workflow.
- **OpenAI Codex** — collaborative engineering assistant; helped design and
  implement the macOS host, iOS 12 client, virtual-display bridge, USB protocol,
  H.264 pipeline, performance improvements, troubleshooting, and documentation.

## Upstream acknowledgement

The Objective-C declarations used to access Apple's undocumented
`CGVirtualDisplay` runtime classes were adapted from the GPL-3.0
[SimpleDisplay](https://github.com/SamuelRioTz/SimpleDisplay) project by
SamuelRioTz. The implementation in this repository is independently integrated
with LegacyPad Display's capture, encoding, and USB transport pipeline.

## Trademarks

This is an independent open-source project. It is not affiliated with or
endorsed by Apple Inc. Apple product and service names are trademarks of their
respective owner.
