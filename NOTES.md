To complete the exercise I am getting inspired by the dependencies.sh as well as main.yml files available in this repository. I am not running this script to achieve the task but simply using it as a inspiration source to accomplish the task.
I have chosen /opt/gnustep as the installation folder. /opt is the folder for non package managed libaries and I would like to avoid mixing this from the source build from local package manager installed libraries.
First things first I start by compling libobj2 dependency for libs-base. Using these flags to to configure the project:
-DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ for explicitly selcting the clang as compiler otherwise it will use my default which is gcc.
-DCMAKE_INSTALL_PREFIX=/opt/gnustep my custom install prefix.
-DTESTS=ON for compiling the test for libobj2 so that I can ran tests after build and verify everything is working as expected
After cmake configure I am issuing ninja to build and run the tests by ctest.
Tests successful -> 100% tests passed, 0 tests failed out of 204
Then I issue the install command to install the libraries on the INSTALL_PREFIX path.
From the master I got 2.2.0 version of libobj2-> 
    PKG_CONFIG_PATH=/opt/gnustep/lib/pkgconfig pkg-config --modversion libobjc
    2.2.0
ABI version:
    ls -l /opt/gnustep/lib/libobjc.so*
    /opt/gnustep/lib/libobjc.so -> libobjc.so.4.6
Git commit hash I build from:
    git -C ~/repos/gnustep-deps/libobjc2 describe --tags
    v2.2-105-gd0b8a04

Next step is to build the build gnustep tools-make from the source.
Setting up pkg config path so that tools-make can find the libobj2 in our custom install location
export PKG_CONFIG_PATH=/opt/gnustep/lib/pkgconfig
After this I am configuring the project using the ./configure script inside that repository.
Again explicitly selecting clang and as linker lld:
CC=clang CXX=clang++ LDFLAGS=-fuse-ld=lld 
and providing our custom install prefix:
--prefix=/opt/gnustep
Then I build and install the tools-make
make && make install

I have added a small alias called gsenv so that I can easily setup my custom environment to be able to build the libs-base with my own compiled library and the tools.
export PKG_CONFIG_PATH=/opt/gnustep/lib/pkgconfig
. /opt/gnustep/share/GNUstep/Makefiles/GNUstep.sh

A small hiccup happened while building the tools-make. Thread support was falsely detected as "no" because, with a custom prefix found via pkg-config, configure didn't set LD_LIBRARY_PATH and its test program couldn't load libobjc.so; So re-ran the configure with LD_LIBRARY_PATH=/opt/gnustep/lib fixed it and I got objc_threaded:=-lpthread in the logs.

Now building the libs-base. Issuing the gsenv alias to configure pkg config paths and proving the GNUstep.sh.
First I run the ./configure script without anyflags because everything it needs to know is provided by the tools-make.
After configuring I just build it using make.
Then I install it to the install_prefix by make install.
Verifying installation succeeded and it linked agains our own compiled objc library.
    ls -l /opt/gnustep/lib | grep gnustep-base
    lrwxrwxrwx    - roza  3 Dec 11:47 libgnustep-base.so -> libgnustep-base.so.1.32
    lrwxrwxrwx    - roza  3 Dec 11:47 libgnustep-base.so.1.32 -> libgnustep-base.so.1.32.0
    .rwxr-xr-x  13M roza  3 Dec 11:45 libgnustep-base.so.1.32.0

    ldd /opt/gnustep/lib/libgnustep-base.so | grep objc
    libobjc.so.4.6 => /opt/gnustep/lib/libobjc.so.4.6 (0x000071f104063000)

I didn't compiled and included the libdispatch. I am not sure if it was needed and in the dependencies.sh it is mentioned optional as well.
I have run the tests after building with:
    make check

First results:
  14679 Passed tests
     43 Dashed hopes
      3 Failed tests
      2 Skipped sets
      1 Failed set

1 Failed set is due to my machine missing the certtool apparently. gnutls-bin is installed as part of the CI/CD pipeline and can be seen in the main.yml file. Installing that and re-running tests solved this problem.
2 Skipped sets related to earlier mentioned missing libdispatch. Since it can not be found it is skipped.
3 Failed tests tests are related to NSURLSession. Hypothesis is that I am running these tests on my Ubuntu 26.04 machine with libcurl 8.18.0. CI/CD runs with Ubuntu 24.04 and thus with a older upstream libcurl version. This could be the culprit but I am not going to investigate this further.

Now on to the next part of the assignment, writing a new test unit test. To do so, tools-make provide the a README and examples to showcase how testing framework works inside this project.
With the help of AI, I found a suitable subject to test on: Tests/base/NSString/componentsSeparatedByCharactersInSet.m. According to Claude, this method was not unit tested and it seemed like a good candidate. Testing framework itself is like any other test framework that you would use. You define in this case a START_SET (a group of tests related to same topic), then you simply write whatever you want to test. You have couple of macros PASS_EQUAL, PASS_EXCEPTION, PASS, etc. Again similar to any other language. The real test start with the actual implementation. First I need to understand characterSetWithCharactersInString what this does and what are possible edge cases. To be able to understand that first I need to understand Objective-C syntax and how things operate there. I break down the function with the help of AI and go over the implementation line by line to really understand what is going on. After some analysis I came up with couple of scenarios and start implementing them. In between different scenarios instead of running the full test suite which takes a bit of time, again like any other testing framework, I filter on my test suite to quickly iterate.

Result of my newly added tests as can be seen in the after-new-test tests.log file:
grep "componentsSeparatedByCharactersInSet.m:" test-results/after-new-test/tests.sum                                                                                                                                                                  15:48
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:22 ... splits on every character in the set
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:26 ... adjacent separators produce an empty component
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:30 ... adjacent separators produce an empty component
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:34 ... leading and trailing separators produce empty components
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:38 ... string without separators returns the whole string
Passed test:     (2026-12-03 15:30:56.334 GMT+1)   componentsSeparatedByCharactersInSet.m:42 ... empty string returns a single empty component
Passed test:     (2026-12-03 15:30:56.335 GMT+1)   componentsSeparatedByCharactersInSet.m:46 ... splits on a predefined character set (whitespace)
Passed test:     (2026-12-03 15:30:56.335 GMT+1)   componentsSeparatedByCharactersInSet.m:50 ... nil separator raises NSInvalidArgumentException