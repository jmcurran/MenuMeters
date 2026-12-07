# Third-party notices

MenuMeters is Copyright (c) 2002-2014 Alex Harper, and its later contributors, among them Yuji Tachikawa. It is free software under the GNU General Public License version 2 (see LICENSE). It also contains code from the projects below, under their own licenses. Most of these notices were missing from the source tree; they are gathered here in full.

This fork removed some code that upstream ships (EMCLoginItem, the Intel SMC reader, Sparkle and the memstatpoller-based memory pressure reading); their notices are in this file's git history (commit e141af3).

## sensors (freedomtan)

hardware_reader/applesilicon_hardware_reader.m is based on fermion-star/apple_sensors' temp_sensor.m, a repository with no license file of its own. temp_sensor.m is based on freedomtan/sensors' sensors.m and carries freedomtan's BSD 3-Clause notice as "the original code's license"; it is below.

```
BSD 3-Clause License

Copyright (c) 2016-2018, "freedom" Koan-Sin Tan
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

* Redistributions of source code must retain the above copyright notice, this
  list of conditions and the following disclaimer.

* Redistributions in binary form must reproduce the above copyright notice,
  this list of conditions and the following disclaimer in the documentation
  and/or other materials provided with the distribution.

* Neither the name of the copyright holder nor the names of its
  contributors may be used to endorse or promote products derived from
  this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

## Squirrel.Mac

isRunningOnReadOnlyVolume in MenuMetersApp/AppDelegate.m is taken from Squirrel.Mac pull request #186. MIT License.

```
The MIT License (MIT)

Copyright (c) 2013 GitHub

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

## Smaller borrowings

- `runCommand` in MenuExtras/MenuMeterNet/MenuMeterNetConfig.m is taken, with small changes, from Kenial's answer on Stack Overflow, https://stackoverflow.com/a/12310154 (September 2012), under Creative Commons Attribution-ShareAlike 3.0, as upstream has shipped it since 2020.
- The application icon, MenuMeters.icns, was provided to the project by Emanuel Batalha in 2019. The Disk Arrows images are based on artwork by Nate Friedman (Docs/History.txt, MenuMeters 1.2).
- The icon and the IOKit declarations in applesilicon_hardware_reader.m have no license recorded in the tree; they are carried as upstream ships them.
