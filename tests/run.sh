#!/bin/bash
# Rebuild libeFF_lib.so and refresh data/common_resources symlinks in each test dir.
# Run from tests/ :  ./run.sh
cd "$(dirname "$0")"
wd=`pwd`

echo "#=========== symlinks"
for d in cpu parity examples lammps view; do
  ( cd $d && ln -sfn ../../data data && ln -sfn ../../cpp/common_resources common_resources )
done

echo "#=========== Compile C++"
cd ../cpp
if [ ! -f Build/CMakeCache.txt ]; then
  cmake -S . -B Build
fi
rm -f Build/libs/Molecular/libeFF_lib.so
cmake --build Build --target eFF_lib
cd $wd

echo "#=========== done. Run tests from their own dirs, e.g.:"
echo "  cd cpu     && python3 -u test_erfx_refit.py"
echo "  cd parity  && python3 -u test_ocl_vs_cpu.py"
echo "  cd examples && python3 -u tutorial_H2O_relax.py dimer"
