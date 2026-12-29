#ifndef NATIVE_WINDOWS_H
#define NATIVE_WINDOWS_H

typedef void (*BridgeProc)(void);

/* Each entry point supplies the exact function types for its ABI. */
extern BridgeProc psn_call_pv;
extern BridgeProc psn_get_sv;
extern BridgeProc psn_sv_2pv_flags;
extern BridgeProc psn_sv_setpvn;
#endif
