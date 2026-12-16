The Blue Alliance v3.6.1

What's new:
- Push notifications register with TBA using a Firebase Installation ID, which replaces Firebase's older tokens. If you're signed in to myTBA, the app switches over when you open it
- Signing out of myTBA has to reach TBA, so that this device stops getting your notifications. If it can't, sign-out shows an error and keeps you signed in
- Everything from the 3.6.0 betas is in this build too

Bug fixes:
- Changing a favorite or subscription no longer sends a silent refresh back to the device you changed it on

Please poke at:
- Update from an earlier build while signed in to myTBA and open the app once: notifications should still arrive, and only once each
- More → Settings → Troubleshoot notifications: every row should be valid, and Ping Device should send one notification. Check again after force-quitting and reopening the app
- Tap a match notification and confirm it opens that match
- Sign out and back in without relaunching, then ping again
- In Airplane mode, Sign Out should show an error and keep you signed in. Turn Airplane mode off and it should work
- Delete the app, reinstall it, and sign in if it asks: a ping should still arrive
