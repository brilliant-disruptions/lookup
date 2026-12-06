# App Store listing

Paste-ready copy for App Store Connect. Character limits in brackets.

## Name and subtitle

- **Name** [30]: `LookUp: Sky Alerts`
- **Subtitle** [30]: `ISS, aurora & Starlink alerts`

## Promotional text [170]

> The space station is overhead in 8 minutes. LookUp taps you just in time,
> tells you exactly where to look, and stays quiet the rest of the week.

## Description

> Step outside right now.
>
> LookUp watches the sky over you and taps you ten minutes before something
> worth seeing: the International Space Station gliding overhead, a fresh
> Starlink train, a chance of aurora, a meteor shower's peak, a solar or
> lunar eclipse, a rocket launch you can see from home.
>
> It only taps you when it's dark enough and clear enough to see it. The rest
> of the time it stays quiet.
>
> WHERE TO LOOK, IN PLAIN WORDS
> "Face west-southwest. It climbs high in the sky, then fades out to the
> east." A countdown, a compass and a sky finder that guides your phone onto
> it, with the pass drawn over the live camera.
>
> EVERYTHING IN YOUR SKY
> A live map of the sky above you: every constellation, the planets, the
> Moon, the Andromeda Galaxy and the Pleiades. For each one LookUp tells
> you whether you'll actually see it tonight, checking the clouds, fog,
> moonlight and how dark your sky is.
>
> MORE THAN THE SPACE STATION
> • Starlink trains in the weeks after a launch
> • Aurora tonight, and live "aurora now" alerts
> • Meteor showers, with the Moon taken into account
> • Solar eclipses, worked out for exactly where you stand: how much of the
>   Sun is covered, when, and whether you're in the path of totality
> • Lunar eclipses and Moon–planet pairings
> • Night and twilight rocket launches visible from where you are
> • The brightest satellites crossing tonight: Hubble, BlueBirds, big rocket stages
> • For photographers: the space station crossing the Sun or Moon, with how
>   far to drive to stand in the path
>
> ON YOUR TERMS
> • Buttons right on the alert: Find it, Tell a friend, Remind me in 5 min
> • Quiet hours, a nightly limit and "only when it's clear"
> • Saved places: home, the cabin, next week's trip
> • Night-vision red mode to keep your eyes dark-adapted
>
> REMEMBER WHAT YOU SAW
> A sky log of mission patches, your own photos and a shareable "your sky year"
> card.
>
> PRIVATE BY DESIGN
> Orbits are computed on your phone. Your rough location is only used to
> fetch the cloud forecast. No account, no tracking.
>
> Free: space station alerts, meteor showers, solar and lunar eclipses,
> planet pairings, the sky map and your log.
>
> LookUp+ is for never missing anything up there: every alert (live aurora
> with a wake-me option, Starlink trains, Tiangong, rocket launches), where
> to go tonight for a clear, dark sky, the whole fortnight ahead at any saved
> place, as many places as you like, photo planning for the station
> crossing the Sun or Moon, and the Pro camera with timelapses that start
> and stop by themselves.
> 7 days free on the yearly plan.

## Keywords [100]

`space station,satellite tracker,northern lights,meteor shower,eclipse,night sky,stargazing,astronomy`

(100 characters. Don't repeat words already in the name or subtitle; Apple
indexes those anyway.)

## Category

- **Primary:** Weather (it's a "what's happening above you right now" app)
- **Secondary:** Education

## Age rating

4+. No objectionable content; answer "None" throughout.

## Screenshots

`test/screenshots/goldens/appstore/` holds ten captioned 1320 × 2868
images (6.9" iPhone, which App Store Connect scales for smaller phones), in
listing order. The first is the one most people see without swiping, so it
shows the product's moment, the tap itself, rather than a screen of the app.
Pip flies the pass through all ten, in the gap between phones, trailing
drops of its light, with a feeling in its eyes to suit each line (happy,
curious, amazed, a wink for the secret patches); on "Meet Pip" it comes up
off the pass, larger, under the words:

1. It taps you before it flies over. *(lock screen with the real alert over the station's pass)*
2. Step outside right now. *(Home: "Go out at 9:22 PM.")*
3. Meet Pip. It shows you where. *(the sky camera, Pip landed on the pass)*
4. Every catch, celebrated. *(You caught it: a new patch, and how many millions were under the same pass)*
5. A patch for everything you catch. *(the Log's patch board, with This season)*
6. Everything in your sky. *(Explore)*
7. Know exactly where to look. *(Look sheet)*
8. Every good night in one list. *(Week)*
9. Catch the station crossing the Moon. *(transit)*
10. Hubble and friends, tonight. *(satellites)*

They're cut from one long night sky, so they flow into each other in the store: each tilted phone straddles the edge into the next image, and one pass's dashed path runs through all ten (`appstore set` and `_StoreSlice` in the test; each screen is rendered on its own and captured first).
Shot 2 uses an evening scene whose times follow the clock it's rendered at:
render it with `TZ=Asia/Kolkata` during the UTC afternoon (or any time zone
where it's then evening) so it reads "Go out at 10:18 PM".
Regenerate after UI changes, in Nashville's time zone so the times read as
evening:

```
TZ=America/Chicago flutter test --update-goldens --run-skipped --tags screenshots test/screenshots
```

Render shots 2 and 7 at evening too: their scenes follow the clock, so a
render after midnight says "This morning, go out at 1:29 AM". Re-render
`appstore set` alone in a time zone where it's then evening:

```
TZ=Pacific/Auckland flutter test --update-goldens --run-skipped test/screenshots/screenshots_test.dart --plain-name 'appstore set'
```

**App preview** (*Meet Pip*, 26 s, 886 × 1920, 30 fps, with a silent stereo
track, as App Store Connect asks): the real first-run intro in the
simulator, so it shows only the app. Reinstall the app, grant location
first so no system prompt shows, and pick a place where it's daytime now,
with the app in that place's time zone. Otherwise night mode turns the
screen red and the times read wrong:

```
D=<simulator udid>; B=com.brilliantdisruptions.lookup
xcrun simctl status_bar $D override --time 9:41 --batteryState charged --batteryLevel 100
xcrun simctl uninstall $D $B; xcrun simctl install $D build/ios/iphonesimulator/Runner.app
xcrun simctl location $D set 37.9838,23.7275          # Athens, in the morning UTC
xcrun simctl privacy $D grant location-always $B
SIMCTL_CHILD_TZ=Europe/Athens xcrun simctl launch $D $B
xcrun simctl io $D recordVideo --codec=h264 intro.mp4
```

Tap the light, Show me my sky, follow Pip to the planet, catch it, and let
the practice pass run. Then cut the waits out and convert with ffmpeg
(`trim` segments → `concat` → `fps=30,scale=887:1920,crop=886:1920`, H.264
at about 10 Mb/s, plus `anullsrc` for the audio track). Don't use *Replay
the intro*: it shows a "Preview · nothing is saved" badge. The video isn't
in git (it's about 25 MB).

## Review notes (for Apple)

> Sky events depend on location and date, so there may be nothing to see
> during review. Settings → "Preview an alert" plays a complete pass in fast
> forward, including the real notification and its buttons. Location is used
> on the device to predict passes; a version rounded to about a kilometre is
> sent to fetch a cloud forecast.
> Camera and Photos are only requested when the user opens the sky camera
> or catches something; LookUp only reads its own "LookUp" album in Photos.

## Links

- **Privacy Policy URL:** https://lookup-relay.brilliant-disruptions.workers.dev/privacy (served by the relay, `relay/src/pages.ts`; deploy the relay first)
- **Support URL:** https://lookup-relay.brilliant-disruptions.workers.dev/support
- **Terms of Use (EULA):** Apple's standard licence. In App Store Connect leave the standard EULA selected, and add this line to the end of the description, as Apple asks for subscription apps: *Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/*
- **Support email:** hello@brilliantdisruptions.com (Settings › Help › Report a problem fills in the app version)

The paywall and the onboarding offer show *Terms of Use · Privacy Policy* under the buttons (`LegalLinks` in `lib/ui/help.dart`), with the price from the store and that it renews until cancelled.

## App Privacy

See [`mac-checklist.md`](mac-checklist.md#app-store-connect-bits).
