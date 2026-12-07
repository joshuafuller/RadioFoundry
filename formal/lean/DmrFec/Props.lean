-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Spec
import DmrFec.Fields
/-!
Properties of the Annex B tables, checked by evaluation (native_decide: trusts the compiler).
-/
namespace DmrFec

-- Each matrix is systematic: row i has a 1 in column i and no other information-column 1s.
def LinCode.systematic (c : LinCode) : Bool :=
  (List.range c.k).all fun i => (c.rows.getD i 0) >>> (c.n - c.k) == 2 ^ (c.k - 1 - i)

theorem golay_sys : golay2008.systematic = true := by native_decide
theorem qr_sys : qr1607.systematic = true := by native_decide
theorem h1712_sys : hamming1712.systematic = true := by native_decide
theorem h1309_sys : hamming1309.systematic = true := by native_decide
theorem h1511_sys : hamming1511.systematic = true := by native_decide
theorem h1611_sys : hamming1611.systematic = true := by native_decide
theorem h0704_sys : hamming0704.systematic = true := by native_decide

-- Minimum distances named in the clause titles.
theorem golay_d : golay2008.minWeight = 8 := by native_decide
theorem qr_d : qr1607.minWeight = 6 := by native_decide
theorem h1712_d : hamming1712.minWeight = 3 := by native_decide
theorem h1309_d : hamming1309.minWeight = 3 := by native_decide
theorem h1511_d : hamming1511.minWeight = 3 := by native_decide
theorem h1611_d : hamming1611.minWeight = 4 := by native_decide
theorem h0704_d : hamming0704.minWeight = 3 := by native_decide

-- Table B.18 agrees with the generator polynomial (B.10) on every unit message (linear, so on all).
theorem rs_table_matches_poly :
    (List.range 9).all (fun i => (List.range 256).all fun v =>
      let m := (List.range 9).map fun j => if j == i then v else 0
      rsParity m == rsParityPoly m) = true := by native_decide

/-- 9.1.1 note: each voice SYNC is the symbol-wise complement of its data SYNC. -/
theorem sync_voice_data_complement :
    (List.range 4).all (fun i => dibitComplement ((syncPatterns.getD (2 * i) ("", 0)).2) ==
      (syncPatterns.getD (2 * i + 1) ("", 0)).2) = true := by native_decide

theorem bptc_component_distance_product :
    hamming1511.minWeight * hamming1309.minWeight = 9 := by native_decide

end DmrFec
