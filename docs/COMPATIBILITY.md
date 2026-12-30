# Which Macs work with Perch

Perch is made for **any Mac with macOS 14 (Sonoma) or later**, with an Apple chip or an Intel processor.

To check yours, click the Apple logo in the top left corner, then **About This Mac**.

**Made for** isn't the same as **tried on**. Perch has only been used by hand on a MacBook Air (M5). See [What has been tested](#what-has-been-tested).

## MacBooks

| Mac | Newest macOS it can run | Perch |
| --- | --- | --- |
| MacBook Air with M1, M2, M3, M4 or M5 | 27 | Yes |
| MacBook Pro with any M1, M2, M3, M4, M5 or M6 chip | 27 | Yes |
| MacBook Neo | 27 | Yes |
| MacBook Pro 16-inch, 2019 (Intel) | 26 | Yes |
| MacBook Pro 13-inch, 2020, four Thunderbolt 3 ports (Intel) | 26 | Yes |
| MacBook Pro 13-inch, 2020, two Thunderbolt 3 ports (Intel) | 15 | Yes |
| MacBook Pro 13-inch and 15-inch, 2018 and 2019 (Intel) | 15 | Yes |
| MacBook Air 2020 (Intel) | 15 | Yes |
| MacBook Air 2018 and 2019 (Intel) | 14 | Yes |
| MacBook Pro 2017 or earlier, MacBook Air 2017 or earlier, 12-inch MacBook | 13 or older | No |

## Desktop Macs

| Mac | Newest macOS it can run | Perch |
| --- | --- | --- |
| iMac, Mac mini, Mac Studio or Mac Pro with an Apple chip | 27 | Yes |
| iMac 27-inch, 2020 (Intel) | 26 | Yes |
| Mac Pro 2019 (Intel) | 26 | Yes |
| iMac 2019 (Intel) | 15 | Yes |
| iMac Pro 2017 (Intel) | 15 | Yes |
| Mac mini 2018 (Intel) | 15 | Yes |
| iMac 2017 or earlier, Mac mini 2014 or earlier, Mac Pro 2013 or earlier | 13 or older | No |

The macOS versions come from Apple's lists for [macOS 14](https://support.apple.com/en-us/105113), [macOS 15](https://support.apple.com/en-us/120282), [macOS 26](https://support.apple.com/en-us/122867) and [macOS 27](https://support.apple.com/127255).

iPhones, iPads, Windows PCs and Chromebooks don't work.

## What you get on each

| Feature | Works on |
| --- | --- |
| Liquid Glass look | macOS 26 or later |
| Frosted glass look, with the same controls | macOS 14 and 15 |
| Memory, CPU load, network, storage | All supported Macs |
| Temperatures | Depends on the model, see below |
| GPU load | Most supported Macs. It stays at 0% if the graphics chip doesn't report it |
| Battery | MacBooks |
| Hide Notch | MacBooks with a notch in the screen |
| Awake, Lid Closed | MacBooks. macOS also needs power and an external display |
| All other switches and actions | All supported Macs |

**Temperatures** are the part most likely to differ. Apple doesn't document the sensors, and their names change between chips. Perch looks for the names known from M1 to M5 and from Intel Macs. If it doesn't recognize any for the CPU or GPU, it shows **–** and lists what it did find under **Other sensors**. On the newest chips, such as M6, this hasn't been checked at all.

## What has been tested

| How | Where |
| --- | --- |
| Used by hand | MacBook Air (M5), macOS 27 |
| Built and run automatically by GitHub after each change | macOS 15 and macOS 26, each on an Apple chip and on Intel. [See the results](https://github.com/Ecso-gif/Perch/actions) |
| Not tested | macOS 14, and every other Mac model |

The automatic runs check that Perch builds and that its readings start. They can't check the panel, real sensors or permissions.

**Does it work on yours?** Please [open an issue](https://github.com/Ecso-gif/Perch/issues) with your Mac model, macOS version and what works or doesn't. It helps everyone with the same Mac.
