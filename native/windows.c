#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include "win-api.h"

/* The Strawberry perl.exe imports RunPerl from its versioned Perl DLL.
 * Use the already relocated import address to identify that module. Never
 * search the filesystem for a DLL or run another loader inside DllMain. */
BridgeProc psn_call_pv;
BridgeProc psn_get_sv;
BridgeProc psn_sv_2pv_flags;
BridgeProc psn_sv_setpvn;

static HMODULE perl_module(void)
{
    const BYTE *base = (const BYTE *)GetModuleHandleW(NULL);
    if (!base) return NULL;
    const IMAGE_DOS_HEADER *dos = (const IMAGE_DOS_HEADER *)base;
    const IMAGE_NT_HEADERS *nt = (const IMAGE_NT_HEADERS *)(base + dos->e_lfanew);
    const IMAGE_DATA_DIRECTORY *dir = &nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
    if (!dir->VirtualAddress) return NULL;
    const IMAGE_IMPORT_DESCRIPTOR *imp = (const IMAGE_IMPORT_DESCRIPTOR *)(base + dir->VirtualAddress);
    for (; imp->Name; ++imp) {
        if (!imp->FirstThunk) continue;
        const IMAGE_THUNK_DATA *iat = (const IMAGE_THUNK_DATA *)(base + imp->FirstThunk);
        HMODULE dll;
        if (GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                               GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                               (LPCSTR)iat->u1.Function, &dll) && GetProcAddress(dll, "RunPerl"))
            return dll;
    }
    return NULL;
}

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID reserved)
{
    (void)instance;
    (void)reserved;
    if (reason != DLL_PROCESS_ATTACH) return TRUE;
    HMODULE dll = perl_module();
    if (!dll) return FALSE;
    psn_call_pv = (BridgeProc)GetProcAddress(dll, "Perl_call_pv");
    psn_get_sv = (BridgeProc)GetProcAddress(dll, "Perl_get_sv");
    psn_sv_2pv_flags = (BridgeProc)GetProcAddress(dll, "Perl_sv_2pv_flags");
    psn_sv_setpvn = (BridgeProc)GetProcAddress(dll, "Perl_sv_setpvn");
    return psn_call_pv && psn_get_sv && psn_sv_2pv_flags && psn_sv_setpvn;
}
