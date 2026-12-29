#!/bin/sh
set -eu
dir=native-build/abi
mkdir -p "$dir"
case $(uname -s) in
  Darwin) link="-bundle -undefined dynamic_lookup";;
  Linux) link="-shared -nostdlib";;
  *) exit 1;;
esac
flags="-O3 -Inative -fPIC -ffreestanding -fno-builtin -fno-stack-protector -fvisibility=hidden -Wall -Wextra"
cc $flags -DENTRY=reverse_single -c develop/abi/bridge.c -o "$dir/single.o"
cc $flags -DENTRY=reverse_multi -DMULTI -c develop/abi/bridge.c -o "$dir/multi.o"
cc $flags $link "$dir/single.o" "$dir/multi.o" native/reverse.c -o "$dir/reverse.so"
nm -u "$dir/reverse.so"

case $(uname -s) in
  Darwin) bundle="-bundle";;
  Linux) bundle="-shared";;
esac
cc -O3 -Wall -Wextra -Inative -fPIC $bundle -pthread develop/abi/channel.c native/reverse.c -o "$dir/worker.so"
nm -u "$dir/worker.so"
cc -O3 -Wall -Wextra -Inative -fPIC $bundle -DSYNCHRONOUS develop/abi/channel.c native/reverse.c -o "$dir/sync.so"
nm -u "$dir/sync.so"
