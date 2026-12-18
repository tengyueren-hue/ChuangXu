#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p build
swiftc Tests/Fixture.swift -o build/abj_fixture
swiftc Sources/{Access,Engine,Actions,Layout,Capacity,LayoutCoordinator,Resize,Decorations,EdgeParking,WindowBar,ScrollPanel,Continuous}.swift Tests/FixedResize.swift Tests/ContinuousResize.swift Tests/HorizontalResize.swift Tests/HorizontalSheet.swift Tests/PanelInput.swift Tests/CapacityTests.swift Tests/main.swift -o build/abj_tests
build/abj_tests "$PWD/build/abj_fixture"
