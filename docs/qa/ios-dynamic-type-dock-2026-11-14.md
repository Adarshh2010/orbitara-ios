# Dynamic Type in the tab bar — 14 November 2026

Removed the custom tab bar's Accessibility 2 text-size ceiling. At Accessibility 1 and above, the compact dock uses larger familiar symbols to preserve five usable 44-point navigation targets; VoiceOver keeps each full tab name and selection state, and long press shows the tab name with its symbol in the large-content viewer. Below that threshold, tab names continue to scale with Dynamic Type.

The iPhoneOS ARM64 Release build succeeds; output is saved at `.local-verification/2026-11-14-dynamic-type-dock-release.log`. No simulator was launched. Check the icon-only dock, contrast and VoiceOver announcements at Accessibility 1 through 5 on-device before considering the full app accessibility pass complete.
