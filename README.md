# FindMyStalker 👀
### See who's tracking you in Find My!

FindMyStalker tells you **who** is looking at your location in Find My, right inside Find My, with alerts using the name in your contacts. **You are only notified when someone picks you** or one of your devices.

---

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="FindMyStalkerIconDark.webp">
    <img src="FindMyStalkerIconLight.webp" width="280" alt="FindMyStalker icon" style="border-radius: 18px;">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/map-dark.webp">
    <img src="Screenshots/map-light.webp" width="30%" alt="People on the map, bigger the more they look, with eyes on whoever is looking right now">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/me-dark.webp">
    <img src="Screenshots/me-light.webp" width="30%" alt="Who's Looking in the Me tab">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/card-dark.webp">
    <img src="Screenshots/card-light.webp" width="30%" alt="Looks on a person's card">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/history-dark.webp">
    <img src="Screenshots/history-light.webp" width="30%" alt="Look History">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/look-dark.webp">
    <img src="Screenshots/look-light.webp" width="30%" alt="One look, with the location they saw">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/settings-dark.webp">
    <img src="Screenshots/settings-light.webp" width="30%" alt="Look Settings">
  </picture>
</p>

---

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/lock-dark.webp">
    <img src="Screenshots/lock-light.webp" width="30%" alt="Alex Kim is looking at your location, on the lock screen">
  </picture>
</p>

| Alert | What happened |
| --- | --- |
| **Alex is looking at your location** | They have you open on the map right now. |
| **Alex is looking at one of your devices** | They have one of your devices open on the map. |
| **Someone is looking at your location** | It's a live look, but the viewer couldn't be matched to anyone. |

Tap an alert to open that person in Find My. Hold a live look alert to see the location they got on a map, with buttons to call or message them.

---

## In Find My

- **A person's card:** new **Looks** section with weekly stats and recent looks. **Notify Me** toggles alerts per person.
- **On the map:** 👀 on someone means they're looking at you right now.
- **The Me tab:** starts with **Who's Looking** (who's looking now, or did last), followed by **Look History** (up to 1,000 looks) and **Look Settings**.
- **Look Settings:** pick Live vs Device alerts, repeat cooldown (1 min to 1 day, default 5 min), **Save My Location**, and **Big Heads** (scales people up on the map the more they look, up to 2x).

Sounds and banners follow your Find My settings in **Settings → Notifications**.

---

## Compatibility

Requires **ElleKit** and a rootless jailbreak that injects into system daemons, such as [Dopamine](https://github.com/opa334/Dopamine), on **iOS 15.0 or later**. NathanLR and Bootstrap are not supported.

Download from **[Releases](https://github.com/shalamand3r/FindMyStalker/releases)** or **[Add my Sileo Repo](https://shalamand3r.github.io)**

---

## How it works

One part hooks `searchpartyd` to watch two incoming signals:

- **Live session invites:** opening you on the map sends an IDS invite from the viewer's phone number or email. The tweak alerts once `searchpartyd` accepts it.
- **Locate commands:** Apple's server sends `START_LOCATE_COMMAND` with the viewer's Find My ID. Only `live` commands count (`shallow` refreshes and widget/background updates are ignored).

The other part loads into Find My itself to add **Looks**, **Who's Looking**, **Look History**, and **Look Settings** using the history saved by `searchpartyd`.

---

## Limits

- Someone signed into **your own Apple ID** usually won't show up (`findmydeviced` isn't told who asked).
- Viewers on iOS 14 or earlier use an older server path that isn't covered.
- Saved locations are the position Find My sent around that time (sent to everyone you share with).
- Viewers using a different address than the one Find My lists are linked automatically when possible; otherwise those looks appear in Look History instead of their card.
- Device looks can only come from your family.

---

## Build

Needs [Theos](https://theos.dev) and an iOS 16.5 SDK.

```sh
gmake package
```

---

<p align="center">
  <a href="https://github.com/shalamand3r/FindMyStalker/releases"><img src="https://img.shields.io/github/downloads/shalamand3r/FindMyStalker/total?style=plastic&logo=github&label=Downloads&color=2acf75"></a>
  <a href="https://ko-fi.com/shalamand3r"><img src="https://img.shields.io/badge/Support%20me-ff5e5b?style=plastic&logo=kofi&labelColor=555" alt="Support me on Ko-fi"></a>
</p>
