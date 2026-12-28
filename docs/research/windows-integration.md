# Windows x64 verification

Run winprobe.exe from a console as a standard user. It creates a hidden top-level window on the calling thread. A successful run exits zero. It leaves Explorer, startup and system preferences alone.

| Exit | Stage |
|---|---|
| 1–2 | Apartment-threaded COM or DWM composition query |
| 3–5 | Module or UTF-16 class-name storage |
| 6–7 | Class registration or window creation |
| 8 | Window DPI, monitor lookup or dispatch of a posted 64-bit sentinel |
| 9–10 | Window destruction or class removal |
| 11 | Direct2D or DirectWrite factory and release |
| 12 | Current process missing from bounded process enumeration |
| 77 | Unsupported host |

The x64 tests expect WNDCLASSW 72/8, MSG 48/8 and GUID 16/4 in bytes for size/alignment. A filtered PeekMessageW removes one posted WM_APP. DispatchMessageW must return the full signed LPARAM through a Blood callback. The upstream UI owns the continuous application message loop.

Factory IIDs come from the Microsoft SDK d2d1.h and dwrite.h. [IUnknown_AtomicRelease](https://learn.microsoft.com/windows/win32/api/shlwapi/nf-shlwapi-iunknown_atomicrelease) releases each owned interface and clears the pointer. Factory creation alone does not verify drawing.

## Interactive checks still required

Run on Windows 10 and 11. Record OS build, graphics adapter, driver, session and compiler. Open the gallery, tab through controls, toggle with keyboard and mouse, switch theme and density independently, restore defaults and verify disabled state. Inspect contrast, Narrator names and focus. Move between monitors at 100, 125, 150, 175, 200 and 250 percent. Repeat after disconnect, resume and remote login. Check resource counts before and after repeated cycles. Record failures and actual screenshots.

The hidden probe does not test transparent windows, real input, monitor enumeration, device loss, UI Automation or named pipes. These remain separate acceptance gates.
