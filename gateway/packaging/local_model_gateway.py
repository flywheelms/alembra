"""The packaged Local Model Gateway's entry point: the Gateway, always in
device mode (`alembra-local-model-gateway [--port P] ...`)."""

import sys

from alembra_gateway.__main__ import main

if __name__ == "__main__":
    args = sys.argv[1:]
    main(args if "--device" in args else ["--device", *args])
