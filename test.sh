#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p build
swiftc Tests/Fixture.swift -o build/abj_fixture
swiftc Sources/{Access,Engine,Actions,Layout,LayoutCoordinator,Resize,Decorations,EdgeParking,WindowBar,ScrollPanel,Continuous}.swift Tests/FixedResize.swift Tests/ContinuousResize.swift Tests/main.swift -o build/abj_tests
build/abj_tests "$PWD/build/abj_fixture"
