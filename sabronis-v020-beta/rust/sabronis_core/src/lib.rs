use godot::prelude::*;

struct SabronisCoreExtension;

#[gdextension]
unsafe impl ExtensionLibrary for SabronisCoreExtension {}

/// Pure-Rust deterministic core module (fully unit-testable without Godot runtime)
pub mod core_math {
    use std::f32::consts::PI;

    #[derive(Clone, Copy, Debug, PartialEq)]
    pub struct Vec3 {
        pub x: f32,
        pub y: f32,
        pub z: f32,
    }

    impl Vec3 {
        #[inline]
        pub const fn new(x: f32, y: f32, z: f32) -> Self {
            Self { x, y, z }
        }
        #[inline]
        pub fn sub(self, o: Self) -> Self {
            Self::new(self.x - o.x, self.y - o.y, self.z - o.z)
        }
        #[inline]
        pub fn length_sq(self) -> f32 {
            self.x * self.x + self.y * self.y + self.z * self.z
        }
        #[inline]
        pub fn dot(self, o: Self) -> f32 {
            self.x * o.x + self.y * o.y + self.z * o.z
        }
        #[inline]
        pub fn normalized_xz(self) -> Self {
            let lsq = self.x * self.x + self.z * self.z;
            if lsq > 1e-6 {
                let inv = lsq.sqrt().recip();
                Self::new(self.x * inv, 0.0, self.z * inv)
            } else {
                Self::new(0.0, 0.0, -1.0)
            }
        }
        #[inline]
        pub fn rotate_y(self, rad: f32) -> Self {
            let (s, c) = rad.sin_cos();
            Self::new(self.x * c + self.z * s, self.y, -self.x * s + self.z * c)
        }
    }

    /// 1. Batch Distance Culling & LOD
    /// Returns per-object byte: 0 = culled, 1 = far/low, 2 = mid, 3 = near/high
    pub fn evaluate_visibility_batch_raw(
        cam_pos: Vec3,
        cam_fwd: Vec3,
        positions: &[Vec3],
        max_dists: &[f32],
        fov_cos: f32,
    ) -> Vec<u8> {
        let n = positions.len();
        let mut out = Vec::with_capacity(n);
        let fwd_len = cam_fwd.length_sq().sqrt();
        let fwd = if fwd_len > 1e-5 {
            let inv = fwd_len.recip();
            Vec3::new(cam_fwd.x * inv, cam_fwd.y * inv, cam_fwd.z * inv)
        } else {
            Vec3::new(0.0, 0.0, -1.0)
        };

        for i in 0..n {
            let max_d = max_dists.get(i).copied().unwrap_or(75.0).max(1.0);
            let max_d_sq = max_d * max_d;
            let diff = positions[i].sub(cam_pos);
            let d_sq = diff.length_sq();
            if d_sq > max_d_sq {
                out.push(0);
                continue;
            }
            // Keep objects within 3m always visible to avoid near-plane popping
            if d_sq > 9.0 {
                let dist = d_sq.sqrt();
                if diff.dot(fwd) < fov_cos * dist {
                    out.push(0);
                    continue;
                }
            }
            let ratio_sq = d_sq / max_d_sq;
            let lod = if ratio_sq < 0.16 {
                3
            } else if ratio_sq < 0.50 {
                2
            } else {
                1
            };
            out.push(lod);
        }
        out
    }

    pub struct AiBatchOut {
        pub target_indices: Vec<i32>,
        pub steer_dirs: Vec<Vec3>,
        pub recommended_states: Vec<i32>,
    }

    /// 2. Batch AI Perception, Faction Targeting & 5-Ray Whisker Steering
    /// target_indices: -2 = Player, 0..N-1 = rival bot index, -1 = none
    /// recommended_states: 0 = PATROL, 1 = INVESTIGATE, 2 = ENGAGED, 3 = RETREAT_HEAL
    pub fn step_ai_batch_raw(
        positions: &[Vec3],
        forwards: &[Vec3],
        factions: &[i32],
        hp_ratios: &[f32],
        alive_flags: &[u8],
        whisker_dists: &[f32],
        player_pos: Vec3,
        player_noise_radius: f32,
        gunshot_positions: &[Vec3],
    ) -> AiBatchOut {
        let n = positions.len();
        let mut target_indices = Vec::with_capacity(n);
        let mut steer_dirs = Vec::with_capacity(n);
        let mut recommended_states = Vec::with_capacity(n);

        const WHISKER_ANGLES_RAD: [f32; 5] = [
            -50.0 * PI / 180.0,
            -25.0 * PI / 180.0,
            0.0,
            25.0 * PI / 180.0,
            50.0 * PI / 180.0,
        ];
        const WHISKER_WEIGHTS: [f32; 5] = [0.75, 1.15, 1.60, 1.15, 0.75];

        let p_noise_sq = player_noise_radius.max(0.0) * player_noise_radius.max(0.0);

        for i in 0..n {
            let alive = alive_flags.get(i).copied().unwrap_or(0) != 0;
            if !alive {
                target_indices.push(-1);
                steer_dirs.push(Vec3::new(0.0, 0.0, 0.0));
                recommended_states.push(0);
                continue;
            }

            let pos = positions[i];
            let fwd = forwards
                .get(i)
                .copied()
                .unwrap_or(Vec3::new(0.0, 0.0, -1.0))
                .normalized_xz();
            let fac = factions.get(i).copied().unwrap_or(0); // 0=Scav, 1=PMC
            let hp_r = hp_ratios.get(i).copied().unwrap_or(1.0);
            let sight_r = if fac == 1 { 32.0_f32 } else { 25.0_f32 };
            let sight_r_sq = sight_r * sight_r;
            let fov_cos = if fac == 1 { 0.50_f32 } else { 0.57_f32 }; // ~120 deg vs ~110 deg

            // A) Utility Target Selection (Player + Opposing Faction Bots)
            let mut best_target: i32 = -1;
            let mut best_score: f32 = -1.0;

            // Evaluate Human Player (-2) with +15 Player Bias
            let to_p = player_pos.sub(pos);
            let dp_sq = to_p.x * to_p.x + to_p.z * to_p.z;
            if dp_sq <= sight_r_sq {
                let dp = dp_sq.sqrt().max(0.01);
                let dot_p = (to_p.x * fwd.x + to_p.z * fwd.z) / dp;
                if dot_p >= fov_cos || dp < 4.0 {
                    let dist_norm = (1.0 - dp / sight_r).clamp(0.0, 1.0);
                    best_score = dist_norm * 50.0 + 30.0 + 15.0;
                    best_target = -2;
                }
            }

            // Evaluate Rival Bots (PMC vs Scav, and solo PMC vs PMC)
            for j in 0..n {
                if i == j {
                    continue;
                }
                if alive_flags.get(j).copied().unwrap_or(0) == 0 {
                    continue;
                }
                let o_fac = factions.get(j).copied().unwrap_or(0);
                let hostile = if fac == 1 {
                    o_fac == 0 || o_fac == 1 // PMC hostile to Scavs & rival PMCs
                } else {
                    o_fac == 1 // Scav hostile to PMCs
                };
                if !hostile {
                    continue;
                }
                let to_o = positions[j].sub(pos);
                let do_sq = to_o.x * to_o.x + to_o.z * to_o.z;
                if do_sq > sight_r_sq {
                    continue;
                }
                let dist_o = do_sq.sqrt().max(0.01);
                let dot_o = (to_o.x * fwd.x + to_o.z * fwd.z) / dist_o;
                if dot_o >= fov_cos || dist_o < 4.0 {
                    let dist_norm = (1.0 - dist_o / sight_r).clamp(0.0, 1.0);
                    let score = dist_norm * 50.0 + 30.0;
                    if score > best_score {
                        best_score = score;
                        best_target = j as i32;
                    }
                }
            }

            // B) 5-Ray Whisker Wall-Sliding Steering
            let base_w = i * 5;
            let mut steer_x = 0.0_f32;
            let mut steer_z = 0.0_f32;
            let mut center_blocked = false;
            for k in 0..5 {
                let d_w = whisker_dists.get(base_w + k).copied().unwrap_or(1.30);
                let r_dir = fwd.rotate_y(WHISKER_ANGLES_RAD[k]);
                if d_w >= 1.25 {
                    steer_x += r_dir.x * WHISKER_WEIGHTS[k];
                    steer_z += r_dir.z * WHISKER_WEIGHTS[k];
                } else {
                    if k == 2 {
                        center_blocked = true;
                    }
                    let push = (1.30 - d_w.clamp(0.0, 1.30)) * 0.9;
                    steer_x -= r_dir.x * push;
                    steer_z -= r_dir.z * push;
                }
            }
            let steer_vec = if !center_blocked && (steer_x * steer_x + steer_z * steer_z) < 0.01 {
                fwd
            } else {
                Vec3::new(steer_x, 0.0, steer_z).normalized_xz()
            };

            // C) Recommended Tactical State
            let needs_heal = (fac == 1 && hp_r < 0.65) || (fac == 0 && hp_r < 0.25);
            let mut heard_threat = dp_sq <= p_noise_sq && player_noise_radius > 0.5;
            if !heard_threat {
                for g in gunshot_positions {
                    let dg = g.sub(pos);
                    if dg.x * dg.x + dg.z * dg.z <= 80.0 * 80.0 {
                        heard_threat = true;
                        break;
                    }
                }
            }
            let rec_state = if needs_heal && best_target != -1 {
                3 // RETREAT_HEAL
            } else if best_target != -1 {
                2 // ENGAGED
            } else if heard_threat {
                1 // INVESTIGATE
            } else {
                0 // PATROL
            };

            target_indices.push(best_target);
            steer_dirs.push(steer_vec);
            recommended_states.push(rec_state);
        }

        AiBatchOut {
            target_indices,
            steer_dirs,
            recommended_states,
        }
    }

    /// 3. Batch Sound Radar Spatial Aggregator
    /// Returns packed [rel_angle_rad, intensity, type_f, ...] sorted by priority, capped at max_blips
    pub fn compute_radar_blips_raw(
        player_pos: Vec3,
        player_yaw: f32,
        sound_positions: &[Vec3],
        sound_types: &[i32],
        sound_radii: &[f32],
        max_blips: usize,
    ) -> Vec<f32> {
        let cap = max_blips.clamp(1, 32);
        let n = sound_positions.len();
        if n == 0 {
            return Vec::new();
        }
        // Godot forward for yaw is (-sin(yaw), 0, -cos(yaw)), right is (cos(yaw), 0, -sin(yaw))
        let (sy, cy) = player_yaw.sin_cos();
        let fwd_x = -sy;
        let fwd_z = -cy;
        let right_x = cy;
        let right_z = -sy;

        let mut scored: Vec<(f32, f32, f32, f32)> = Vec::with_capacity(n);
        for i in 0..n {
            let stype = sound_types.get(i).copied().unwrap_or(0);
            let max_r = sound_radii
                .get(i)
                .copied()
                .unwrap_or(if stype == 1 { 95.0 } else { 28.0 })
                .max(1.0);
            let dx = sound_positions[i].x - player_pos.x;
            let dz = sound_positions[i].z - player_pos.z;
            let d_sq = dx * dx + dz * dz;
            if d_sq > max_r * max_r || d_sq < 0.64 {
                continue;
            }
            let dist = d_sq.sqrt();
            let prox = (1.0 - dist / max_r).clamp(0.12, 1.0);
            let rel_x = dx * right_x + dz * right_z;
            let rel_f = dx * fwd_x + dz * fwd_z;
            let rel_ang = rel_x.atan2(rel_f); // -PI..+PI
            let priority = prox + if stype == 1 { 0.35 } else { 0.0 };
            scored.push((priority, rel_ang, prox, stype as f32));
        }

        scored.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap_or(std::cmp::Ordering::Equal));
        if scored.len() > cap {
            scored.truncate(cap);
        }

        let mut out = Vec::with_capacity(scored.len() * 3);
        for (_, ang, inten, tf) in scored {
            out.push(ang);
            out.push(inten);
            out.push(tf);
        }
        out
    }

    pub struct BallisticHitOut {
        pub updated_limb_hps: Vec<f32>,
        pub final_damage: f32,
        pub armor_damage: f32,
        pub bleed_triggered: bool,
        pub fracture_triggered: bool,
        pub is_fatal: bool,
    }

    /// 4. Ballistics, Armor Penetration & 7-Limb Damage Solver (deterministic xorshift64)
    pub fn resolve_ballistic_hit_raw(
        base_damage: f32,
        ammo_pen: f32,
        armor_tier: i32,
        armor_durability_ratio: f32,
        hit_limb_idx: i32,
        limb_hps: &[f32],
        limb_max_hps: &[f32],
        rng_seed: i64,
    ) -> BallisticHitOut {
        let mut hps = if limb_hps.is_empty() {
            vec![35.0, 85.0, 70.0, 60.0, 60.0, 65.0, 65.0]
        } else {
            limb_hps.to_vec()
        };
        let n = hps.len();
        let limb_idx = (hit_limb_idx.max(0) as usize).min(n.saturating_sub(1));

        // Deterministic xorshift64
        let mut state: u64 = (rng_seed as u64) ^ 0x9E37_79B9_7F4A_7C15;
        if state == 0 {
            state = 0xDEAD_BEEF_CAFE_BABE;
        }
        let mut next_f32 = || -> f32 {
            state ^= state << 13;
            state ^= state >> 7;
            state ^= state << 17;
            ((state >> 40) as f32) / ((1u32 << 24) as f32)
        };

        // Armor mitigation only applies to Head (0), Chest (1), Stomach (2)
        let dur = armor_durability_ratio.clamp(0.0, 1.0);
        let mut dmg = base_damage.max(0.0);
        let mut armor_dmg = 0.0_f32;
        if limb_idx <= 2 && armor_tier > 0 && dur > 0.001 {
            let eff_armor = (armor_tier as f32) * 10.0 * (0.35 + 0.65 * dur);
            let pen_ratio = (ammo_pen / eff_armor.max(1.0)).clamp(0.0, 1.5);
            let reduction = if pen_ratio >= 1.0 {
                0.10
            } else {
                (1.0 - pen_ratio).clamp(0.15, 0.78) * (0.45 + 0.55 * dur)
            };
            armor_dmg = dmg * (0.45 + 0.10 * (4.0 - armor_tier as f32).max(0.0));
            dmg = (dmg * (1.0 - reduction)).max(1.0);
        }

        // Apply to target limb + blacked-limb spillover
        let prev_hp = hps[limb_idx];
        let overflow = if prev_hp <= 0.0 {
            dmg
        } else if dmg > prev_hp {
            hps[limb_idx] = 0.0;
            dmg - prev_hp
        } else {
            hps[limb_idx] = prev_hp - dmg;
            0.0
        };

        if overflow > 0.0 && n > 1 {
            let spillover_mult = if limb_idx == 2 { 1.0 } else { 0.7 };
            let total_spill = overflow * spillover_mult;
            let alive_cnt = hps.iter().filter(|&&h| h > 0.0).count();
            if alive_cnt > 0 {
                let per_limb = total_spill / (alive_cnt as f32);
                for h in &mut hps {
                    if *h > 0.0 {
                        *h = (*h - per_limb).max(0.0);
                    }
                }
            }
        }

        // Clamp against max_hps if provided
        for i in 0..n {
            if let Some(&mx) = limb_max_hps.get(i) {
                if mx > 0.0 {
                    hps[i] = hps[i].clamp(0.0, mx);
                }
            }
        }

        let bleed_chance = if dmg >= 18.0 { 0.42 } else { 0.16 };
        let fracture_chance = if limb_idx >= 3 && dmg >= 22.0 { 0.35 } else { 0.0 };
        let bleed_triggered = next_f32() < bleed_chance;
        let fracture_triggered = fracture_chance > 0.0 && next_f32() < fracture_chance;

        let total_hp: f32 = hps.iter().sum();
        let head_dead = hps.first().copied().unwrap_or(1.0) <= 0.0;
        let chest_dead = hps.get(1).copied().unwrap_or(1.0) <= 0.0;
        let is_fatal = head_dead || chest_dead || total_hp <= 0.0;

        BallisticHitOut {
            updated_limb_hps: hps,
            final_damage: dmg,
            armor_damage: armor_dmg,
            bleed_triggered,
            fracture_triggered,
            is_fatal,
        }
    }

    /// Batch Bot Simulation & Animation LOD classifier (0=sleep/dead, 1=far 85m..cull, 2=mid 45m..85m, 3=near <45m).
    #[inline]
    pub fn evaluate_bot_lod_batch_raw(
        cam_pos: Vec3,
        bot_positions: &[Vec3],
        alive_flags: &[u8],
        far_cull_dist: f32,
    ) -> Vec<u8> {
        let n = bot_positions.len();
        let mut out = vec![0u8; n];
        let cull_sq = if far_cull_dist > 1.0 {
            far_cull_dist * far_cull_dist
        } else {
            160.0 * 160.0
        };
        const MID_SQ: f32 = 45.0 * 45.0;
        const FAR_SQ: f32 = 85.0 * 85.0;
        for i in 0..n {
            if alive_flags.get(i).copied().unwrap_or(1) == 0 {
                out[i] = 0;
                continue;
            }
            let p = bot_positions[i];
            let dx = p.x - cam_pos.x;
            let dy = p.y - cam_pos.y;
            let dz = p.z - cam_pos.z;
            let d2 = dx * dx + dy * dy + dz * dz;
            if d2 > cull_sq {
                out[i] = 0;
            } else if d2 > FAR_SQ {
                out[i] = 1;
            } else if d2 > MID_SQ {
                out[i] = 2;
            } else {
                out[i] = 3;
            }
        }
        out
    }

    pub struct TacticalHuntNavOut {
        pub steer_dirs: Vec<Vec3>,
        pub search_points: Vec<Vec3>,
        pub should_keep_hunting: Vec<u8>,
    }

    /// Batch Tactical Memory Hunting (LKP Search Sweeps) + Wall-Sliding Anti-Stuck Steering.
    /// Guarantees output steering vector never pushes directly into wall_normal.
    pub fn compute_tactical_hunt_and_nav_raw(
        bot_positions: &[Vec3],
        bot_forwards: &[Vec3],
        desired_targets: &[Vec3],
        lkp_positions: &[Vec3],
        memory_timers: &[f32],
        whisker_dists: &[f32],
        wall_normals: &[Vec3],
        stuck_levels: &[i32],
        factions: &[i32],
        sweep_indices: &[i32],
    ) -> TacticalHuntNavOut {
        let n = bot_positions.len();
        let mut steer_dirs = Vec::with_capacity(n);
        let mut search_points = Vec::with_capacity(n);
        let mut should_keep_hunting = Vec::with_capacity(n);

        const ANGLES: [f32; 5] = [
            -0.87266463,
            -0.43633231,
            0.0,
            0.43633231,
            0.87266463,
        ];
        const SWEEP_OFFSETS: [(f32, f32); 4] = [
            (0.95, 6.5),
            (-0.95, 6.5),
            (0.25, 8.5),
            (-1.65, 7.5),
        ];

        for i in 0..n {
            let pos = bot_positions[i];
            let fwd = bot_forwards.get(i).copied().unwrap_or(Vec3::new(0.0, 0.0, -1.0));
            let tgt = desired_targets.get(i).copied().unwrap_or(pos);
            let lkp = lkp_positions.get(i).copied().unwrap_or(tgt);
            let mem_t = memory_timers.get(i).copied().unwrap_or(0.0);
            let wall_n_raw = wall_normals.get(i).copied().unwrap_or(Vec3::new(0.0, 0.0, 0.0));
            let stuck = stuck_levels.get(i).copied().unwrap_or(0);
            let fac = factions.get(i).copied().unwrap_or(0);
            let sw_idx = (sweep_indices.get(i).copied().unwrap_or(0).rem_euclid(4)) as usize;

            should_keep_hunting.push(if mem_t > 0.0 { 1 } else { 0 });

            // 1. Tactical Search Sweep Point around LKP
            let mut app_x = lkp.x - pos.x;
            let mut app_z = lkp.z - pos.z;
            let app_len = (app_x * app_x + app_z * app_z).sqrt();
            if app_len > 0.1 {
                app_x /= app_len;
                app_z /= app_len;
            } else {
                let fl = (fwd.x * fwd.x + fwd.z * fwd.z).sqrt().max(1e-5);
                app_x = fwd.x / fl;
                app_z = fwd.z / fl;
            }
            let (ang_off, base_r) = SWEEP_OFFSETS[sw_idx];
            let radius = if fac == 1 { base_r * 1.15 } else { base_r * 0.85 };
            let ca = ang_off.cos();
            let sa = ang_off.sin();
            let sx = app_x * ca - app_z * sa;
            let sz = app_x * sa + app_z * ca;
            search_points.push(Vec3::new(lkp.x + sx * radius, lkp.y, lkp.z + sz * radius));

            // 2. Desired horizontal direction
            let mut dx = tgt.x - pos.x;
            let mut dz = tgt.z - pos.z;
            let dlen = (dx * dx + dz * dz).sqrt();
            if dlen > 0.05 {
                dx /= dlen;
                dz /= dlen;
            } else {
                let fl = (fwd.x * fwd.x + fwd.z * fwd.z).sqrt().max(1e-5);
                dx = fwd.x / fl;
                dz = fwd.z / fl;
            }

            let base_w = i * 5;
            let mut w = [1.3f32; 5];
            for k in 0..5 {
                w[k] = whisker_dists.get(base_w + k).copied().unwrap_or(1.3).clamp(0.0, 2.0);
            }
            let left_clear = w[0] + w[1];
            let right_clear = w[3] + w[4];
            let side_sign: f32 = if left_clear >= right_clear { -1.0 } else { 1.0 };

            // 3. Whisker-weighted open-space steering & corner escape
            let mut sx_sum = 0.0f32;
            let mut sz_sum = 0.0f32;
            if stuck >= 2 {
                let esc_ang = side_sign * 1.8326;
                let ec = esc_ang.cos();
                let es = esc_ang.sin();
                sx_sum = dx * ec - dz * es;
                sz_sum = dx * es + dz * ec;
            } else if stuck == 1 || w[2] < 0.85 {
                for k in 0..5 {
                    let c = ANGLES[k].cos();
                    let s = ANGLES[k].sin();
                    let rx = dx * c - dz * s;
                    let rz = dx * s + dz * c;
                    let clearance = w[k] * w[k];
                    let center_bias = if k == 2 { 0.85 } else { 1.15 };
                    sx_sum += rx * clearance * center_bias;
                    sz_sum += rz * clearance * center_bias;
                }
            } else {
                sx_sum = dx;
                sz_sum = dz;
            }

            let slen = (sx_sum * sx_sum + sz_sum * sz_sum).sqrt();
            let (mut ox, mut oz) = if slen > 1e-4 {
                (sx_sum / slen, sz_sum / slen)
            } else {
                (-dz * side_sign, dx * side_sign)
            };

            // 4. Hard Wall-Normal Projection: NEVER push into a wall we are touching!
            let wn_len = (wall_n_raw.x * wall_n_raw.x + wall_n_raw.z * wall_n_raw.z).sqrt();
            if wn_len > 0.1 {
                let wnx = wall_n_raw.x / wn_len;
                let wnz = wall_n_raw.z / wn_len;
                let into_wall = ox * wnx + oz * wnz;
                if into_wall < 0.15 {
                    let mut tx = ox - wnx * into_wall;
                    let mut tz = oz - wnz * into_wall;
                    let tlen = (tx * tx + tz * tz).sqrt();
                    if tlen < 0.15 {
                        tx = -wnz * side_sign;
                        tz = wnx * side_sign;
                    } else {
                        tx /= tlen;
                        tz /= tlen;
                    }
                    ox = tx * 0.88 + wnx * 0.47;
                    oz = tz * 0.88 + wnz * 0.47;
                    let olen = (ox * ox + oz * oz).sqrt().max(1e-5);
                    ox /= olen;
                    oz /= olen;
                }
            }

            steer_dirs.push(Vec3::new(ox, 0.0, oz));
        }

        TacticalHuntNavOut {
            steer_dirs,
            search_points,
            should_keep_hunting,
        }
    }

    /// Spatial O(N^2) Scav 2-way chatter pair finder in native Rust (zero GDScript loop).
    /// Returns [idx_a, idx_b] for the closest relaxed same-faction pair within max_pair_dist
    /// and within max_player_dist of the player, or [-1, -1] if none.
    pub fn find_chatter_pair_raw(
        bot_positions: &[Vec3],
        factions: &[i32],
        relaxed_flags: &[u8],
        player_pos: Vec3,
        target_faction: i32,
        max_pair_dist: f32,
        max_player_dist: f32,
    ) -> [i32; 2] {
        let n = bot_positions.len();
        let pair_sq = max_pair_dist * max_pair_dist;
        let plr_sq = max_player_dist * max_player_dist;
        let mut best_score = f32::MAX;
        let mut best_pair = [-1i32, -1i32];

        for i in 0..n {
            if relaxed_flags.get(i).copied().unwrap_or(0) == 0
                || factions.get(i).copied().unwrap_or(-1) != target_faction
            {
                continue;
            }
            let pi = bot_positions[i];
            let dpx = pi.x - player_pos.x;
            let dpz = pi.z - player_pos.z;
            let dpi_sq = dpx * dpx + dpz * dpz;
            if dpi_sq > plr_sq {
                continue;
            }
            for j in (i + 1)..n {
                if relaxed_flags.get(j).copied().unwrap_or(0) == 0
                    || factions.get(j).copied().unwrap_or(-1) != target_faction
                {
                    continue;
                }
                let pj = bot_positions[j];
                let dx = pi.x - pj.x;
                let dy = pi.y - pj.y;
                let dz = pi.z - pj.z;
                let d_ij_sq = dx * dx + dy * dy + dz * dz;
                if d_ij_sq <= pair_sq && d_ij_sq >= 0.25 {
                    let score = dpi_sq + d_ij_sq * 2.0;
                    if score < best_score {
                        best_score = score;
                        best_pair = [i as i32, j as i32];
                    }
                }
            }
        }
        best_pair
    }
}

use core_math::{
    compute_radar_blips_raw, compute_tactical_hunt_and_nav_raw, find_chatter_pair_raw,
    resolve_ballistic_hit_raw, step_ai_batch_raw, Vec3,
};

#[derive(GodotClass)]
#[class(base=RefCounted)]
pub struct SabronisPerfCore {
    base: Base<RefCounted>,
}

#[godot_api]
impl IRefCounted for SabronisPerfCore {
    fn init(base: Base<RefCounted>) -> Self {
        Self { base }
    }
}

#[godot_api]
impl SabronisPerfCore {
    #[func]
    fn get_core_version(&self) -> GString {
        GString::from("sabronis_core 0.3.1 (Rust GDExtension — Hunt + Anti-Stuck + Spatial Voice Core)")
    }

    /// Zero-copy direct slice visibility & LOD batch evaluation (no intermediate Vec<Vec3> allocation).
    #[func]
    fn evaluate_visibility_batch(
        &self,
        cam_pos: Vector3,
        cam_forward: Vector3,
        positions: PackedVector3Array,
        max_dists: PackedFloat32Array,
        fov_cos: f32,
    ) -> PackedByteArray {
        let pos_slice = positions.as_slice();
        let dist_slice = max_dists.as_slice();
        let n = pos_slice.len();
        let mut out = vec![0u8; n];
        let fwd_len = (cam_forward.x * cam_forward.x
            + cam_forward.y * cam_forward.y
            + cam_forward.z * cam_forward.z)
            .sqrt();
        let (fx, fy, fz) = if fwd_len > 1e-6 {
            (cam_forward.x / fwd_len, cam_forward.y / fwd_len, cam_forward.z / fwd_len)
        } else {
            (0.0, 0.0, -1.0)
        };
        let fov_cos_clamped = fov_cos.clamp(-1.0, 1.0);
        for i in 0..n {
            let p = pos_slice[i];
            let dx = p.x - cam_pos.x;
            let dy = p.y - cam_pos.y;
            let dz = p.z - cam_pos.z;
            let dist_sq = dx * dx + dy * dy + dz * dz;
            let max_d = dist_slice.get(i).copied().unwrap_or(110.0).max(1.0);
            if dist_sq > max_d * max_d {
                out[i] = 0;
                continue;
            }
            if dist_sq > 144.0 {
                let inv_d = 1.0 / dist_sq.sqrt();
                let dot = (dx * fx + dy * fy + dz * fz) * inv_d;
                if dot < fov_cos_clamped {
                    out[i] = 0;
                    continue;
                }
            }
            let ratio_sq = dist_sq / (max_d * max_d);
            out[i] = if ratio_sq < 0.16 {
                3
            } else if ratio_sq < 0.50 {
                2
            } else {
                1
            };
        }
        PackedByteArray::from(out.as_slice())
    }

    /// Zero-copy Bot Simulation & Animation LOD batch classifier (0=sleep/dead, 1=far, 2=mid, 3=near).
    #[func]
    fn evaluate_bot_lod_batch(
        &self,
        cam_pos: Vector3,
        bot_positions: PackedVector3Array,
        alive_flags: PackedByteArray,
        far_cull_dist: f32,
    ) -> PackedByteArray {
        let pos_slice = bot_positions.as_slice();
        let alive_slice = alive_flags.as_slice();
        let n = pos_slice.len();
        let mut out = vec![0u8; n];
        let cull_sq = if far_cull_dist > 1.0 {
            far_cull_dist * far_cull_dist
        } else {
            160.0 * 160.0
        };
        const MID_SQ: f32 = 45.0 * 45.0;
        const FAR_SQ: f32 = 85.0 * 85.0;
        for i in 0..n {
            if alive_slice.get(i).copied().unwrap_or(1) == 0 {
                out[i] = 0;
                continue;
            }
            let p = pos_slice[i];
            let dx = p.x - cam_pos.x;
            let dy = p.y - cam_pos.y;
            let dz = p.z - cam_pos.z;
            let d2 = dx * dx + dy * dy + dz * dz;
            out[i] = if d2 > cull_sq {
                0
            } else if d2 > FAR_SQ {
                1
            } else if d2 > MID_SQ {
                2
            } else {
                3
            };
        }
        PackedByteArray::from(out.as_slice())
    }

    #[func]
    fn step_ai_batch(
        &self,
        positions: PackedVector3Array,
        forwards: PackedVector3Array,
        factions: PackedInt32Array,
        hp_ratios: PackedFloat32Array,
        alive_flags: PackedByteArray,
        whisker_dists: PackedFloat32Array,
        player_pos: Vector3,
        player_noise_radius: f32,
        gunshot_positions: PackedVector3Array,
    ) -> VarDictionary {
        let pts: Vec<Vec3> = positions
            .as_slice()
            .iter()
            .map(|p| Vec3::new(p.x, p.y, p.z))
            .collect();
        let fwds: Vec<Vec3> = forwards
            .as_slice()
            .iter()
            .map(|p| Vec3::new(p.x, p.y, p.z))
            .collect();
        let shots: Vec<Vec3> = gunshot_positions
            .as_slice()
            .iter()
            .map(|p| Vec3::new(p.x, p.y, p.z))
            .collect();

        let res = step_ai_batch_raw(
            &pts,
            &fwds,
            factions.as_slice(),
            hp_ratios.as_slice(),
            alive_flags.as_slice(),
            whisker_dists.as_slice(),
            Vec3::new(player_pos.x, player_pos.y, player_pos.z),
            player_noise_radius,
            &shots,
        );

        let steer_packed: PackedVector3Array = res
            .steer_dirs
            .iter()
            .map(|v| Vector3::new(v.x, v.y, v.z))
            .collect();

        let mut d = VarDictionary::new();
        let _ = d.insert("target_indices", &PackedInt32Array::from(res.target_indices.as_slice()));
        let _ = d.insert("steer_dirs", &steer_packed);
        let _ = d.insert(
            "recommended_states",
            &PackedInt32Array::from(res.recommended_states.as_slice()),
        );
        d
    }

    /// Batch Tactical Memory Hunt (LKP Sweep Points) + Wall-Slide Anti-Stuck Steering.
    #[func]
    fn compute_tactical_hunt_and_nav_batch(
        &self,
        bot_positions: PackedVector3Array,
        bot_forwards: PackedVector3Array,
        desired_targets: PackedVector3Array,
        lkp_positions: PackedVector3Array,
        memory_timers: PackedFloat32Array,
        whisker_dists: PackedFloat32Array,
        wall_normals: PackedVector3Array,
        stuck_levels: PackedInt32Array,
        factions: PackedInt32Array,
        sweep_indices: PackedInt32Array,
    ) -> VarDictionary {
        let to_v3 = |arr: &PackedVector3Array| -> Vec<Vec3> {
            arr.as_slice().iter().map(|p| Vec3::new(p.x, p.y, p.z)).collect()
        };
        let bp = to_v3(&bot_positions);
        let bf = to_v3(&bot_forwards);
        let dt = to_v3(&desired_targets);
        let lk = to_v3(&lkp_positions);
        let wn = to_v3(&wall_normals);

        let res = compute_tactical_hunt_and_nav_raw(
            &bp,
            &bf,
            &dt,
            &lk,
            memory_timers.as_slice(),
            whisker_dists.as_slice(),
            &wn,
            stuck_levels.as_slice(),
            factions.as_slice(),
            sweep_indices.as_slice(),
        );

        let steer_packed: PackedVector3Array = res
            .steer_dirs
            .iter()
            .map(|v| Vector3::new(v.x, v.y, v.z))
            .collect();
        let sweep_packed: PackedVector3Array = res
            .search_points
            .iter()
            .map(|v| Vector3::new(v.x, v.y, v.z))
            .collect();

        let mut d = VarDictionary::new();
        let _ = d.insert("steer_dirs", &steer_packed);
        let _ = d.insert("search_points", &sweep_packed);
        let _ = d.insert(
            "should_keep_hunting",
            &PackedByteArray::from(res.should_keep_hunting.as_slice()),
        );
        d
    }

    /// Spatial Rust finder for relaxed 2-way Scav chatter pairs (<=12m apart, <=35m from player).
    #[func]
    fn find_chatter_pair_batch(
        &self,
        bot_positions: PackedVector3Array,
        factions: PackedInt32Array,
        relaxed_flags: PackedByteArray,
        player_pos: Vector3,
        target_faction: i32,
        max_pair_dist: f32,
        max_player_dist: f32,
    ) -> PackedInt32Array {
        let pts: Vec<Vec3> = bot_positions
            .as_slice()
            .iter()
            .map(|p| Vec3::new(p.x, p.y, p.z))
            .collect();
        let pair = find_chatter_pair_raw(
            &pts,
            factions.as_slice(),
            relaxed_flags.as_slice(),
            Vec3::new(player_pos.x, player_pos.y, player_pos.z),
            target_faction,
            max_pair_dist,
            max_player_dist,
        );
        PackedInt32Array::from(&pair[..])
    }

    #[func]
    fn compute_radar_blips(
        &self,
        player_pos: Vector3,
        player_yaw: f32,
        sound_positions: PackedVector3Array,
        sound_types: PackedInt32Array,
        sound_radii: PackedFloat32Array,
        max_blips: i32,
    ) -> PackedFloat32Array {
        let pts: Vec<Vec3> = sound_positions
            .as_slice()
            .iter()
            .map(|p| Vec3::new(p.x, p.y, p.z))
            .collect();
        let res = compute_radar_blips_raw(
            Vec3::new(player_pos.x, player_pos.y, player_pos.z),
            player_yaw,
            &pts,
            sound_types.as_slice(),
            sound_radii.as_slice(),
            max_blips.max(1) as usize,
        );
        PackedFloat32Array::from(res.as_slice())
    }

    #[func]
    fn resolve_ballistic_hit(
        &self,
        base_damage: f32,
        ammo_pen: f32,
        armor_tier: i32,
        armor_durability_ratio: f32,
        hit_limb_idx: i32,
        limb_hps: PackedFloat32Array,
        limb_max_hps: PackedFloat32Array,
        rng_seed: i64,
    ) -> VarDictionary {
        let res = resolve_ballistic_hit_raw(
            base_damage,
            ammo_pen,
            armor_tier,
            armor_durability_ratio,
            hit_limb_idx,
            limb_hps.as_slice(),
            limb_max_hps.as_slice(),
            rng_seed,
        );
        let mut d = VarDictionary::new();
        let _ = d.insert(
            "updated_limb_hps",
            &PackedFloat32Array::from(res.updated_limb_hps.as_slice()),
        );
        let _ = d.insert("final_damage", res.final_damage);
        let _ = d.insert("armor_damage", res.armor_damage);
        let _ = d.insert("bleed_triggered", res.bleed_triggered);
        let _ = d.insert("fracture_triggered", res.fracture_triggered);
        let _ = d.insert("is_fatal", res.is_fatal);
        d
    }
}

#[cfg(test)]
mod tests {
    use super::core_math::*;
    use std::f32::consts::PI;

    #[test]
    fn test_find_chatter_pair_batch() {
        let bots = vec![
            Vec3::new(10.0, 0.0, 0.0),
            Vec3::new(16.0, 0.0, 0.0), // 6m from bot 0 -> valid Scav pair!
            Vec3::new(12.0, 0.0, 0.0), // PMC -> ignored
            Vec3::new(90.0, 0.0, 0.0), // too far from player
        ];
        let fac = vec![0, 0, 1, 0];
        let rel = vec![1u8, 1, 1, 1];
        let pair = find_chatter_pair_raw(&bots, &fac, &rel, Vec3::new(0.0, 0.0, 0.0), 0, 12.0, 35.0);
        assert_eq!(pair, [0, 1]);
    }

    #[test]
    fn test_wall_slide_never_pushes_into_wall() {
        let pos = vec![Vec3::new(0.0, 0.0, 0.0)];
        let fwd = vec![Vec3::new(0.0, 0.0, -1.0)];
        let tgt = vec![Vec3::new(0.0, 0.0, -10.0)];
        let lkp = vec![Vec3::new(0.0, 0.0, -10.0)];
        let mem = vec![25.0];
        let whisk = vec![1.3, 1.1, 0.2, 0.4, 0.5];
        let wall_n = vec![Vec3::new(0.0, 0.0, 1.0)];
        let stuck = vec![1];
        let fac = vec![1];
        let sw = vec![0];

        let out = compute_tactical_hunt_and_nav_raw(
            &pos, &fwd, &tgt, &lkp, &mem, &whisk, &wall_n, &stuck, &fac, &sw,
        );
        assert_eq!(out.should_keep_hunting[0], 1);
        let s = out.steer_dirs[0];
        let dot_wall = s.x * wall_n[0].x + s.z * wall_n[0].z;
        assert!(dot_wall >= 0.0, "Steer pushed into wall! dot={}", dot_wall);
    }

    #[test]
    fn test_hunt_memory_and_sweep_points() {
        let pos = vec![Vec3::new(0.0, 0.0, 0.0), Vec3::new(10.0, 0.0, 10.0)];
        let fwd = vec![Vec3::new(0.0, 0.0, -1.0), Vec3::new(1.0, 0.0, 0.0)];
        let tgt = vec![Vec3::new(0.0, 0.0, -20.0), Vec3::new(15.0, 0.0, 10.0)];
        let lkp = vec![Vec3::new(0.0, 0.0, -20.0), Vec3::new(15.0, 0.0, 10.0)];
        let mem = vec![18.0, 0.0];
        let whisk = vec![1.3; 10];
        let wall_n = vec![Vec3::new(0.0, 0.0, 0.0); 2];
        let stuck = vec![0, 0];
        let fac = vec![1, 0];
        let sw = vec![0, 1];

        let out = compute_tactical_hunt_and_nav_raw(
            &pos, &fwd, &tgt, &lkp, &mem, &whisk, &wall_n, &stuck, &fac, &sw,
        );
        assert_eq!(out.should_keep_hunting, vec![1, 0]);
        let dx = out.search_points[0].x - lkp[0].x;
        let dz = out.search_points[0].z - lkp[0].z;
        let d = (dx * dx + dz * dz).sqrt();
        assert!(d > 5.0 && d < 10.0, "Unexpected sweep distance: {}", d);
    }

    #[test]
    fn test_bot_lod_batch_tiers() {
        let cam = Vec3::new(0.0, 0.0, 0.0);
        let bots = vec![
            Vec3::new(15.0, 0.0, 0.0),  // near -> 3
            Vec3::new(60.0, 0.0, 0.0),  // mid  -> 2
            Vec3::new(110.0, 0.0, 0.0), // far  -> 1
            Vec3::new(190.0, 0.0, 0.0), // cull -> 0
            Vec3::new(5.0, 0.0, 0.0),   // dead -> 0
        ];
        let alive = vec![1u8, 1, 1, 1, 0];
        let out = evaluate_bot_lod_batch_raw(cam, &bots, &alive, 160.0);
        assert_eq!(out, vec![3, 2, 1, 0, 0]);
    }

    #[test]
    fn test_visibility_batch_500_props() {
        let mut positions = Vec::with_capacity(500);
        let mut max_dists = Vec::with_capacity(500);
        for i in 0..500 {
            let z = -((i as f32) * 0.5);
            positions.push(Vec3::new(0.0, 0.0, z));
            max_dists.push(60.0);
        }
        let out = evaluate_visibility_batch_raw(
            Vec3::new(0.0, 0.0, 0.0),
            Vec3::new(0.0, 0.0, -1.0),
            &positions,
            &max_dists,
            0.35,
        );
        assert_eq!(out.len(), 500);
        assert_eq!(out[1], 3); // 0.5m -> near/high
        assert_eq!(out[60], 2); // 30m -> mid
        assert_eq!(out[100], 1); // 50m -> far/low
        assert_eq!(out[200], 0); // 100m -> culled
    }

    #[test]
    fn test_ai_batch_empty_and_pmc_vs_scav() {
        let empty = step_ai_batch_raw(&[], &[], &[], &[], &[], &[], Vec3::new(0.0, 0.0, 0.0), 0.0, &[]);
        assert!(empty.target_indices.is_empty());

        let positions = vec![Vec3::new(0.0, 0.0, 0.0), Vec3::new(0.0, 0.0, -12.0)];
        let forwards = vec![Vec3::new(0.0, 0.0, -1.0), Vec3::new(0.0, 0.0, 1.0)];
        let factions = vec![0, 1]; // Scav vs PMC
        let hp_ratios = vec![1.0, 0.50]; // PMC < 65% -> should recommend RETREAT_HEAL (3)
        let alive = vec![1, 1];
        let whiskers = vec![1.3; 10];
        let res = step_ai_batch_raw(
            &positions,
            &forwards,
            &factions,
            &hp_ratios,
            &alive,
            &whiskers,
            Vec3::new(100.0, 0.0, 100.0),
            0.0,
            &[],
        );
        assert_eq!(res.target_indices[0], 1);
        assert_eq!(res.target_indices[1], 0);
        assert_eq!(res.recommended_states[0], 2); // Scav ENGAGED
        assert_eq!(res.recommended_states[1], 3); // PMC RETREAT_HEAL
    }

    #[test]
    fn test_sound_radar_wrap_and_cap() {
        let mut pos = Vec::new();
        let mut types = Vec::new();
        let mut radii = Vec::new();
        for i in 0..15 {
            pos.push(Vec3::new((i as f32) * 2.0 + 2.0, 0.0, -5.0));
            types.push(i % 2);
            radii.push(90.0);
        }
        let blips = compute_radar_blips_raw(Vec3::new(0.0, 0.0, 0.0), 0.0, &pos, &types, &radii, 8);
        assert_eq!(blips.len(), 8 * 3);
        for chunk in blips.chunks_exact(3) {
            assert!(chunk[0] >= -PI && chunk[0] <= PI);
            assert!(chunk[1] > 0.0 && chunk[1] <= 1.0);
        }
    }

    #[test]
    fn test_ballistic_blacked_limb_spillover() {
        let hps = vec![35.0, 85.0, 70.0, 0.0, 60.0, 65.0, 65.0]; // left arm already blacked
        let max_hps = vec![35.0, 85.0, 70.0, 60.0, 60.0, 65.0, 65.0];
        let res = resolve_ballistic_hit_raw(30.0, 25.0, 4, 1.0, 3, &hps, &max_hps, 42);
        assert_eq!(res.updated_limb_hps[3], 0.0);
        // Spillover must reduce chest & other living limbs
        assert!(res.updated_limb_hps[1] < 85.0);
        assert!(!res.is_fatal);

        // Fatal headshot check
        let fatal = resolve_ballistic_hit_raw(80.0, 60.0, 1, 0.2, 0, &hps, &max_hps, 99);
        assert_eq!(fatal.updated_limb_hps[0], 0.0);
        assert!(fatal.is_fatal);
    }
}
