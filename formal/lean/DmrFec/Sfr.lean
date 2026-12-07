-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Fields
/-!
The SFR framing choice around TS 102 361-1 5.1.4.2 and table 9.2. Role and Auto are RadioFoundry policy;
the result selects the standard BS, TS1, TS2, or MS synchronization family.
-/
namespace DmrFec

def sfrResolveFraming (role framing : Nat) : Nat :=
  if framing != 0 && framing < 4 then framing else if role = 2 || role = 4 then 3 else 2

def sfrOutboundSync (framing inboundSlot : Nat) : Nat :=
  if framing = 3 then 1 else if framing = 2 then if inboundSlot = 0 then 3 else 2 else 0

def sfrInboundAccepted (inboundSlot sync : Nat) : Bool :=
  sync = 0 || sync = (if inboundSlot = 0 then 2 else 3)

def dmrToSfrSync (family : Nat) : Nat :=
  if family = 2 then 1 else if family = 3 then 2 else if family = 4 then 3 else 0

def sfrToDmrSync (sync : Nat) : Nat := [1, 2, 3, 4].getD sync 1

def sfrCrcInfo (mask : Nat) (body : List Nat) : List Nat :=
  let crc := crcCcitt (bitsOfBytes body) ^^^ (mask * 0x0101)
  body ++ [crc >>> 8, crc &&& 0xff]

end DmrFec
