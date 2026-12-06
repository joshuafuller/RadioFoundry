-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Bptc
/-!
TS 102 361-1 V2.7.1 9.1.1 (SYNC, table 9.2), 9.1.2 (EMB: CC, PI, LCSS, QR(16,7,6)), 9.1.3 (SLOT: CC, Data Type,
Golay(20,8); placed as 10 bits each side of the sync, 6.2), 9.3.3 (LCSS, table 9.20), 9.3.6 (Data Type, table 9.22).
-/
namespace DmrFec

def syncPatterns : List (String × Nat) :=
  [("bs_voice", 0x755FD7DF75F7), ("bs_data", 0xDFF57D75DF5D), ("ms_voice", 0x7F7D5DD57DFD),
   ("ms_data", 0xD5D7F77FD757), ("ts1_voice", 0x5D577F7757FF), ("ts1_data", 0xF7FDD5DDFD55),
   ("ts2_voice", 0x7DFFD5F55D5F), ("ts2_data", 0xD7557F5FF7F5)]

def dataTypes : List (String × Nat) :=
  [("pi_header", 0), ("voice_lc_header", 1), ("terminator_lc", 2), ("csbk", 3), ("mbc_header", 4), ("mbc_cont", 5),
   ("data_header", 6), ("rate_1_2", 7), ("rate_3_4", 8), ("idle", 9), ("rate_1", 10), ("usbd", 11)]

def lcssValues : List (String × Nat) := [("single", 0), ("first", 1), ("last", 2), ("continuation", 3)]

/-- The SYNC patterns are each other's symbol-wise complement (voice vs data). Dibits map to symbols 01 +3, 00 +1,
10 -1, 11 -3 (TS 102 361-1 table 10.3), so negating a symbol flips the high bit of its dibit. -/
def dibitComplement (x : Nat) : Nat := x ^^^ 0xAAAAAAAAAAAA

def embPdu (cc : Nat) (pi : Bool) (lcss : Nat) : Nat := qr1607.encode (cc * 8 + (if pi then 4 else 0) + lcss)

/-- The 264-bit burst with only the slot type set. -/
def slotTypeBurst (cc dt : Nat) : List Bool :=
  let cw := natBits 20 (golay2008.encode (cc * 16 + dt))
  List.replicate 98 false ++ cw.take 10 ++ List.replicate 48 false ++ cw.drop 10 ++ List.replicate 98 false

end DmrFec
