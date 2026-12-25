# Scientific and Crystallographic Reference

This document describes the mathematical conventions, crystallographic group definitions, structure voxelization pipelines, and deliberate pedagogical simplifications implemented in crystalminer, verified directly against [`../../mods/crystalminer/symmetry.lua`](../../mods/crystalminer/symmetry.lua), [`../../mods/crystalminer/elements.lua`](../../mods/crystalminer/elements.lua), [`../../mods/crystalminer/stereo.lua`](../../mods/crystalminer/stereo.lua), [`../../mods/crystalminer/structures.lua`](../../mods/crystalminer/structures.lua), [`../../mods/crystalminer/exhibit_live.lua`](../../mods/crystalminer/exhibit_live.lua), [`../../mods/crystalminer/content.lua`](../../mods/crystalminer/content.lua), and [`../../mods/crystalminer/guides.lua`](../../mods/crystalminer/guides.lua). It is intended for crystallography instructors, reviewers, and contributors auditing scientific accuracy.

---

## 1. Exact doubled-integer affine engine (`symmetry.lua`)

### 1.1 Doubled coordinates ($2x + 1$)

A voxel at integer grid position $(x, y, z) \in \mathbb{Z}^3$ occupies $[x - \tfrac{1}{2}, x + \tfrac{1}{2}]^3$ in Luanti world space. To represent symmetry elements passing **through voxel centres** (odd-width regions) and **between voxels** (even-width unit cells, half-cell screw shifts, and glide reflections) without floating-point arithmetic, `symmetry.lua` maps every voxel centre to **doubled integer coordinates**:

$$\mathbf{c} = (2x + 1,\; 2y + 1,\; 2z + 1) \in (2\mathbb{Z} + 1)^3$$

In doubled coordinates:
- Voxel centres have strictly **odd** components; voxel faces, edges, and corners have **even** components.
- A region of size $(s_x, s_y, s_z)$ starting at minimum node $(x_0, y_0, z_0)$ has its geometric centre at $\mathbf{o} = (2x_0 + s_x,\; 2y_0 + s_y,\; 2z_0 + s_z) \in \mathbb{Z}^3$ (`anchor = "centre"`), or at floor level $o_y = 2y_0 + 1$ (`anchor = "floor"`).
- Every crystallographic operation acts as an exact integer affine map $\mathbf{r}' = \mathbf{W}\mathbf{r} + \mathbf{t}$ with $\mathbf{W} \in \mathbb{Z}^{3 \times 3}$ and $\mathbf{t} \in \mathbb{Z}^3$, parsed from Jones faithful strings (`S.parse`, e.g. `"-y,x,z+1/4"` scaled against doubled cell lengths $2\mathbf{L}$).
- Whenever $s_a$ and all translation shifts satisfy grid parity, every image coordinate $v'_a = (\mathbf{W}(\mathbf{c} - \mathbf{o}) + \mathbf{t})_a + o_a$ is guaranteed to be odd (`v % 2 == 1` verified in `add_image`), mapping back to integer voxel $x'_a = (v'_a - 1)/2$ with zero rounding error across arbitrary group compositions.

### 1.2 Crystal-to-world axis conjugation

Crystallographic generators in `symmetry.lua` and `content.lua` are written in right-handed crystal axes $(x\text{ east},\; y\text{ north},\; z\text{ up})$. Luanti uses left-handed world coordinates $(X\text{ east},\; Y\text{ up},\; Z\text{ north})$. `S.region` conjugates every crystal-frame operation by the signed permutation `S.CRYSTAL_TO_WORLD = S.parse("x,z,y")` ($\mathbf{P}^\top = \mathbf{P}^{-1}$):

$$\mathbf{o}_{\text{world}} = \mathbf{P}\,\mathbf{o}_{\text{crystal}}\,\mathbf{P}^\top$$

When generating plain-language rotation descriptions (`S.turn_angle`, `S.describe_op`), the cross-product sign is inverted to compensate for left-handed world coordinates, so a $+90^\circ$ rotation (`-y,x,z`) around the vertical axis is consistently described as *"a quarter turn (90 degrees, anticlockwise seen from above)"*.

### 1.3 Basis-independent operation classification

`S.kind(o)` classifies the linear part $\mathbf{W}$ of every crystallographic operation solely from its determinant and trace—invariants under any change of basis (including the non-orthogonal $120^\circ$ hexagonal basis):

| $\det(\mathbf{W})$ | $\operatorname{tr}(\mathbf{W}) = +3$ | $\operatorname{tr}(\mathbf{W}) = +2$ | $\operatorname{tr}(\mathbf{W}) = +1$ | $\operatorname{tr}(\mathbf{W}) = 0$ | $\operatorname{tr}(\mathbf{W}) = -1$ | $\operatorname{tr}(\mathbf{W}) = -2$ | $\operatorname{tr}(\mathbf{W}) = -3$ |
|---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| **$+1$ (proper)** | `1` | `6` | `4` | `3` | `2` | — | — |
| **$-1$ (improper)** | — | — | `m` ($\equiv \bar{2}$) | `-3` | `-4` | `-6` | `-1` |

For periodic groups (`periods = 2L`, with doubled translation lattice $\boldsymbol{\Lambda} = 2L_1\mathbb{Z} \oplus 2L_2\mathbb{Z} \oplus 2L_3\mathbb{Z}$), `S.intrinsic(o)` computes $n$ times the cycle sum over the linear order $n$ ($\mathbf{W}^n = \mathbf{I}$):

$$n\,\bar{\mathbf{t}} = \sum_{k=0}^{n-1} \mathbf{W}^k \mathbf{t} \in \mathbb{Z}^3$$

Because shifting the coset representative by a lattice vector $\boldsymbol{\ell} \in \boldsymbol{\Lambda}$ adds $\sum_{k=0}^{n-1} \mathbf{W}^k \boldsymbol{\ell}$ to $n\bar{\mathbf{t}}$, a periodic operation has a non-trivial intrinsic translational (screw, glide, or lattice-translation) component if and only if

$$\sum_{k=0}^{n-1} \mathbf{W}^k \mathbf{t} \notin \left(\sum_{k=0}^{n-1} \mathbf{W}^k\right) \boldsymbol{\Lambda}.$$

For axis-aligned operations ($\mathbf{W}$ diagonal), this condition reduces to $\bar{t}_a \not\equiv 0 \pmod{2L_a}$ for at least one axis $a$. For axis-mixing signed-permutation operations (such as diagonal reflections in `p4g`), `S.describe_op` decomposes $\mathbf{W}$ into disjoint signed coordinate cycles and tests each positive-sign cycle of length $c$ via $\bigl(n\bar{t}_a / (n/c)\bigr) \not\equiv 0 \pmod{\gcd_{\text{cycle}}(2L)}$, preventing symmorphic diagonal mirrors (e.g. `y+1/2, x+1/2, z` in `Weave Tiles`, whose coset contains the pure mirror `y-1/2, x+1/2, z`) from being misclassified as glides.

---

## 2. The cubic-grid constraint: 32 point groups and 17 plane groups

By the **crystallographic restriction theorem**, rotational symmetries compatible with a 3D periodic lattice are restricted to orders $1, 2, 3, 4,$ and $6$, yielding exactly **32 crystallographic point groups** (crystal classes) in 3D and **17 plane groups** in 2D (Aroyo, 2016).

A cubic voxel grid imposes a stricter geometric constraint (`S.fits_grid`): an affine operation maps $\mathbb{Z}^3$ isometrically onto $\mathbb{Z}^3$ if and only if its linear matrix $\mathbf{W}$ is a $3 \times 3$ **signed permutation matrix** (`S.is_signed_permutation`: exactly one $\pm 1$ per row and column), i.e., an element of the order-48 octahedral group $O_h = m\bar{3}m$.

- **25 of the 32 point groups** are subgroups of $m\bar{3}m$ and operate directly on cubic voxels (`fits_grid == true`), placing trigonal $3$ and $\bar{3}$ axes along the cube body diagonal `[111]` (`z,x,y`).
- **7 hexagonal point groups** (`6`, `-6`, `6/m`, `622`, `6mm`, `-62m`, `6/mmm`) require $60^\circ$ rotations ($\cos 60^\circ = \tfrac{1}{2}$, $\sin 60^\circ = \tfrac{\sqrt{3}}{2} \notin \mathbb{Q}$), which cannot map $\mathbb{Z}^3$ onto itself. In `symmetry.lua`, these 7 groups are represented exactly as integer matrices in a **$120^\circ$ hexagonal basis** ($\mathbf{a}_1$ along $+x$, $\mathbf{a}_2$ at $120^\circ$ in the $xy$-plane, $\mathbf{c}$ along $+z$), allowing exact group closure, signature verification, and stereographic projection (`stereo.lua`), while `Impossible Room` and `/symmetry 6` teach learners why hexagonal crystals require a $120^\circ$ lattice rather than cubic blocks.
- Likewise, **12 of the 17 plane groups** (`p1, p2, pm, pg, cm, pmm, pmg, pgg, cmm, p4, p4m, p4g`) act directly on square/rectangular integer cells (`fits_grid == true`), whereas the **5 hexagonal/trigonal plane groups** (`p3, p3m1, p31m, p6, p6m`, all symmorphic) are cataloged in the $120^\circ$ hexagonal basis (`hexagonal_basis = true`).

### 2.1 Complete catalog of the 32 crystallographic point groups (`S.POINT_GROUPS`)

| Crystal system | H–M symbol | Order | Generators (crystal axes, $z$ up) | Fits cubic grid? | Active world(s) in curriculum |
|---|---|---:|---|:---:|---|
| Triclinic | `1` | 1 | *(identity only)* | Yes | `impossible_room`, `free_lab` (initial) |
| Triclinic | `-1` | 2 | `-x,-y,-z` | Yes | `inversion_core` |
| Monoclinic | `2` | 2 | `-x,-y,z` | Yes | `twofold_yard` |
| Monoclinic | `m` | 2 | `x,-y,z` | Yes | `mirror_plaza` (`-x,y,z` setting) |
| Monoclinic | `2/m` | 4 | `-x,-y,z`; `x,y,-z` | Yes | `monoclinic_cube` |
| Orthorhombic | `222` | 4 | `-x,-y,z`; `-x,y,-z` | Yes | *(Free Lab `/symmetry 222` & `/challenge`)* |
| Orthorhombic | `mm2` | 4 | `x,-y,z`; `-x,y,z` | Yes | `twin_mirrors` |
| Orthorhombic | `mmm` | 8 | `-x,y,z`; `x,-y,z`; `x,y,-z` | Yes | `orthorhombic_cube` |
| Tetragonal | `4` | 4 | `-y,x,z` | Yes | `fourfold_tower` |
| Tetragonal | `-4` | 4 | `y,-x,-z` | Yes | `rotoinversion_room` |
| Tetragonal | `4/m` | 8 | `-y,x,z`; `x,y,-z` | Yes | `mystery_lab` (hidden target) |
| Tetragonal | `422` | 8 | `-y,x,z`; `-x,y,-z` | Yes | *(Free Lab)* |
| Tetragonal | `4mm` | 8 | `-y,x,z`; `x,-y,z` | Yes | `square_court` |
| Tetragonal | `-42m` | 8 | `y,-x,-z`; `-x,y,-z` | Yes | *(Free Lab)* |
| Tetragonal | `4/mmm` | 16 | `-y,x,z`; `x,-y,z`; `x,y,-z` | Yes | *(Free Lab)* |
| Trigonal | `3` | 3 | `z,x,y` | Yes (`[111]`) | `diagonal_cube` |
| Trigonal | `-3` | 6 | `-z,-x,-y` | Yes (`[111]`) | `bar_three_room` |
| Trigonal | `32` | 6 | `z,x,y`; `-y,-x,-z` | Yes (`[111]`) | *(Free Lab)* |
| Trigonal | `3m` | 6 | `z,x,y`; `y,x,z` | Yes (`[111]`) | *(Free Lab)* |
| Trigonal | `-3m` | 12 | `-z,-x,-y`; `y,x,z` | Yes (`[111]`) | *(Free Lab)* |
| Cubic | `23` | 12 | `z,x,y`; `-x,-y,z` | Yes | *(Free Lab)* |
| Cubic | `m-3` | 24 | `z,x,y`; `-x,-y,z`; `-x,-y,-z` | Yes | *(Free Lab)* |
| Cubic | `432` | 24 | `z,x,y`; `-y,x,z` | Yes | *(Free Lab)* |
| Cubic | `-43m` | 24 | `z,x,y`; `y,-x,-z` | Yes | *(Free Lab & diamond site symmetry)* |
| Cubic | `m-3m` | 48 | `z,x,y`; `-y,x,z`; `-x,-y,-z` | Yes | `kaleidoscope` |
| Hexagonal | `6` | 6 | `x-y,x,z` | No ($120^\circ$) | *(Explained on `/symmetry 6`)* |
| Hexagonal | `-6` | 6 | `-y,x-y,z`; `x,y,-z` | No ($120^\circ$) | *(Explained on `/symmetry -6`)* |
| Hexagonal | `6/m` | 12 | `x-y,x,z`; `x,y,-z` | No ($120^\circ$) | *(Explained on `/symmetry 6/m`)* |
| Hexagonal | `622` | 12 | `x-y,x,z`; `y,x,-z` | No ($120^\circ$) | *(Explained on `/symmetry 622`)* |
| Hexagonal | `6mm` | 12 | `x-y,x,z`; `-y,-x,z` | No ($120^\circ$) | *(Explained on `/symmetry 6mm`)* |
| Hexagonal | `-62m` | 12 | `-y,x-y,z`; `x,y,-z`; `y,x,z` | No ($120^\circ$) | *(Explained on `/symmetry -62m`)* |
| Hexagonal | `6/mmm` | 24 | `x-y,x,z`; `y,x,-z`; `x,y,-z` | No ($120^\circ$) | *(Explained on `/symmetry 6/mmm`)* |

---

## 3. Hermann–Mauguin notation, *International Tables* conventions, and symbol normalization

crystalminer uses standard **short Hermann–Mauguin (H–M)** symbols following *International Tables for Crystallography, Volume A* (ITVolA; Aroyo, 2016), introducing Schoenflies equivalents (`Cs`, `C2`, `C2v`, `C4v`) parenthetically on guide boards where molecular chemistry courses commonly use them.

### 3.1 Symbol normalization and alias resolution (`S.normalize`)

`S.normalize(symbol)` strips whitespace, normalizes Unicode minus (`−`) and overline (`‾`) characters to ASCII `-`, and resolves an explicit crystallographic alias table (`symmetry.lua:430-447`):

- **Improper operation identities**: `-2` resolves to `m` ($\bar{2} \equiv m$); `3/m` resolves to `-6` ($3/m \equiv \bar{6}$).
- **Axis-choice and hexagonal/trigonal setting variants**:
  - Orthorhombic: `2mm`, `m2m` $\to$ `mm2`
  - Tetragonal: `-4m2` $\to$ `-42m`
  - Trigonal: `321`, `312` $\to$ `32`; `3m1`, `31m` $\to$ `3m`; `-3m1`, `-31m`, `-32/m`, `-32/m1`, `-312/m` $\to$ `-3m`
  - Hexagonal: `-6m2` $\to$ `-62m` *(Note: in `symmetry.lua:412`, canonical `-62m` uses the vertical mirror generator `"y,x,z"` whose normal in the $120^\circ$ basis corresponds to secondary `<100>` 2-fold axes and tertiary `<210>` mirrors—with `[001]` primary in ITVolA hexagonal H–M notation—matching ITVolA `-62m`, while `-6m2` maps cleanly as an orientation alias.)*
- **Full Hermann–Mauguin symbols**: `2/m2/m2/m` $\to$ `mmm`; `4/m2/m2/m` $\to$ `4/mmm`; `6/m2/m2/m` $\to$ `6/mmm`; `2/m-3` $\to$ `m-3`; `4/m-32/m` $\to$ `m-3m` (with or without internal spaces, e.g. `"2/m 2/m 2/m"`).
- **Strict unbarred shorthand**: Unbarred spellings are accepted **only** for the unambiguous crystal classes where no proper group of the same digits exists (`m3` $\to$ `m-3`, `m3m` $\to$ `m-3m`, `43m` $\to$ `-43m`, `42m`/`4m2` $\to$ `-42m`, `62m`/`6m2` $\to$ `-62m`). Non-existent barred symbols such as `-32`, `-422`, or `-622` return `nil` rather than silently stripping `-` and resolving to proper chiral groups.

### 3.2 3D symmetry-element markers (`elements.lua`)

`E.dots(r)` computes deduplicated 3D marker coordinates using ITVolA graphical symbols so elements remain distinguishable independently of colour:
- `2`-fold axis: yellow lens (`#FFD700`, `crystalminer_sym_2.png`)
- `3`-fold axis: green equilateral triangle (`#32CD32`, `crystalminer_sym_3.png`)
- `-3` rotoinversion axis: green triangle with central ring (`#32CD32`, `crystalminer_sym_-3.png`) + white inversion centre disc (`crystalminer_centre.png`)
- `4`-fold axis: red square (`#FF3030`, `crystalminer_sym_4.png`)
- `-4` rotoinversion axis: open purple square enclosing a filled 2-fold lens (`#B040FF`, `crystalminer_sym_-4.png`; similarly `-6` uses an open hexagon enclosing a filled 3-fold triangle, `crystalminer_sym_-6.png`, following ITVolA graphical symbols). Because $(\bar{4})^2 = 2$ (and $(\bar{6})^2 = 3$), `elements.lua:152` suppresses the redundant `2`-fold lens marker along `-4` poles (and `3`-fold triangle along `-6` poles), matching ITVolA and `stereo.lua`.
- Mirror plane (`m`): light-blue dot outline and sparse interior grid (`#40C0FF`, solved in $O(N^2)$ over the two non-pivot coordinates).
- Periodic unit cells (`r.cell ~= nil`): orange wireframe edges (`#FF8C00`) around every cell in the supercell.

---

## 4. Point groups, plane groups, space groups, and finite-cluster `/whatsymmetry`

### 4.1 Periodic supercell regions in crystalminer

crystalminer distinguishes point-group regions (fixed origin, finite invariant box) from periodic lattice regions (`spec.cell` and `spec.counts` in `S.region`, evaluated with torus wrap-around `S.modulo`; Graw & Stalke, 2022):

| World | Tier | Symbol | Group type | Cell size (nodes) | Supercell counts | Total build box | Multiplicity (1 general block) |
|---|:---:|---|---|---|---|---|---:|
| `translation_hall` | 1 | `P1` | 3D space group | $8 \times 8 \times 8$ | $3 \times 3 \times 3$ ($27$ cells) | $24 \times 24 \times 24$ | $1 \times 27 = 27$ |
| `screw_hall` | 4 | `P2_1` | 3D space group | $6 \times 6 \times 6$ | $3 \times 3 \times 3$ ($27$ cells) | $18 \times 18 \times 18$ | $2 \times 27 = 54$ |
| `glide_hall` | 4 | `Pa` | 3D space group | $6 \times 6 \times 6$ | $4 \times 1 \times 4$ ($16$ cells) | $24 \times 6 \times 24$ | $2 \times 16 = 32$ |
| `spiral_tower` | 4 | `P4_1` | 3D space group | $8 \times 8 \times 8$ | $2 \times 3 \times 2$ ($12$ cells) | $16 \times 24 \times 16$ | $4 \times 12 = 48$ |
| `mirror_tiles` | 4 | `pmm` | 2D plane group | $6 \times 1 \times 6$ | $6 \times 1 \times 6$ ($36$ tiles) | $36 \times 1 \times 36$ | $4 \times 36 = 144$ |
| `glide_tiles` | 4 | `pgg` | 2D plane group | $6 \times 1 \times 6$ | $6 \times 1 \times 6$ ($36$ tiles) | $36 \times 1 \times 36$ | $4 \times 36 = 144$ |
| `pinwheel_tiles` | 4 | `p4` | 2D plane group | $6 \times 1 \times 6$ | $6 \times 1 \times 6$ ($36$ tiles) | $36 \times 1 \times 36$ | $4 \times 36 = 144$ |
| `weave_tiles` | 4 | `p4g` | 2D plane group | $6 \times 1 \times 6$ | $6 \times 1 \times 6$ ($36$ tiles) | $36 \times 1 \times 36$ | $8 \times 36 = 288$ |

### 4.2 Finite-box `/whatsymmetry` caveat

`S.detect(nodes)` computes the exact **3D point group** of the finite set of placed voxels by testing all 48 signed-permutation operations of $m\bar{3}m$ about the midpoint of the build's 3D bounding box (every cubic-grid signed-permutation symmetry of a non-empty finite set maps its axis-aligned bounding box onto itself and therefore fixes this midpoint).

Two mathematical consequences arise when running `/whatsymmetry` inside periodic regions (`live.region.cell ~= nil`):
1. **Truncation of periodic translations, screws, and glides**: Because a real space group acts on an infinite lattice $\mathbb{R}^3$, truncating a `P1`, `P2_1`, `Pa`, or `P4_1` pattern to a finite supercell breaks translational, screw, and glide invariance at the supercell boundary, typically leaving finite-cluster point symmetry `1` (or a proper/mirror subgroup if the motif sits symmetrically within the supercell).
2. **1-block-thick horizontal mid-plane mirror ($Y \to -Y$)**: The four Pattern Garden worlds (`pmm`, `pgg`, `p4`, `p4g`) have vertical thickness `cell[2] = 1` ($y = y_0$). Considered as a 3D slab of $1 \times 1 \times 1$ cubes, every 1-block-flat pattern is invariant under 3D reflection across its horizontal mid-plane $y = y_0$. Consequently, a 2D chiral `p4` pinwheel cluster centered on a 4-fold point has 3D point symmetry `4/m` (acquiring the horizontal mirror and an emergent inversion centre), and a 2D mirror-free `pgg` cluster around a 2-fold point has 3D point symmetry `2/m`.

To prevent learner confusion, `whatsymmetry` (`mods/crystalminer/init.lua:2119-2125`) automatically appends an explicit explanation whenever `live.region.cell` is present:
> *"Note: /whatsymmetry reports the 3D point group of the finite block cluster (ignoring periodic lattice translations, screws, and glides, and treating a 1-block-flat tile layer as horizontally symmetric)."*

---

## 5. Chirality, handedness, and improper symmetry operations

A bounded 3D structure is **chiral** if its mirror image cannot be superimposed onto the original by any proper rigid motion $(\mathbf{R}, \mathbf{u}) \in SE(3)$ ($\det \mathbf{R} = +1$), and **achiral** otherwise. Equivalently, a finite structure is achiral if and only if its 3D point group contains at least one **improper symmetry operation** ($\det \mathbf{W} = -1$).

In 3D crystallography, an improper symmetry operation is not limited to a **mirror plane** ($m \equiv \bar{2}$) or an **inversion centre** ($\bar{1}$): point group **`-4`** ($S_4$) is the unique crystallographic point group that has **neither a mirror plane nor an inversion centre** (since $(\bar{4})^2 = 2$, not $\bar{1}$) yet is strictly **achiral**, because its $\bar{4}$ rotoinversion maps the shape onto its mirror-inverted image up to a $90^\circ$ proper rotation.

- On the Workshop **Try-it Pad** (`5 \times 5 \times 5` build box), lever verification (`apply_lever`) tests exact mathematical achirality on improper levers (`M`, `I`) by calling `S.detect(keys)` and checking whether any detected symmetry operation satisfies `S.det(o) < 0`.
- Both the museum glossary (`content.lua:46`) and the Try-it Pad explanation (`init.lua:1653-1657`) state the exact condition: *"an achiral shape has an improper symmetry operation (a mirror plane, an inversion centre, or a rotoinversion such as -4)"*.
- In periodic 3D crystals (`Spiral Tower`), crystalminer also introduces **enantiomorphic space-group pairs** ($4_1$ right-handed vs. $4_3$ left-handed screw axes; $3_1$ vs. $3_2$ in $\alpha$-quartz), where mirror reflection reverses the handedness of the helical screw axis itself.

---

## 6. Stereographic projection convention (`stereo.lua`)

The HUD stereogram (`mods/crystalminer/stereo.lua`) projects the point group (or, for periodic regions, the crystal class `S.linear_parts(g)`) onto the unit equatorial disc looking down the **world vertical axis** (`+Y` = crystal `+z`), with **east (`+u`) to the right** and **north (`+v`) upward**:

$$(u, v) = \left(\frac{d_x}{1 + |d_z|},\; \frac{d_y}{1 + |d_z|}\right), \qquad \|\mathbf{d}\| = 1$$

- **General-position poles**: Copies of the general unit vector $\mathbf{d}_0 = \text{norm}(0.37, 0.16, 0.91)$ (chosen outside every symmetry plane and axis of all 32 point groups) are drawn as 5 px filled gold dots (`above`, $d_z \ge 0$) and enclosing 11 px ivory open rings (`below`, $d_z < 0$, drawn before `above`), so coincident $+z$/$-z$ poles in all 10 horizontal-mirror point groups render as a distinct concentric dot-inside-ring bull's-eye.
- **Mirror planes**: A horizontal mirror ($n_z = \pm 1$) is drawn around the outer circular rim; vertical and inclined mirrors trace the upper-hemisphere great-circle arc ($d_z \ge 0$).
- **Rotation and rotoinversion poles**: Each pole displays only its highest-rank symbol (`rank`: $2 < 3 < \bar{3} = \bar{4} < 4 < \bar{6} < 6$), using ITVolA figure-ground symbols: an open square enclosing a filled 2-fold lens for $\bar{4}$ (`crystalminer_st_m4.png`) and an open hexagon enclosing a filled equilateral triangle for $\bar{6} \equiv 3/m$ (`crystalminer_st_m6.png`). For the 7 hexagonal groups, `hex_to_cart` and `cart_to_hex` convert between the $120^\circ$ lattice basis and Cartesian coordinates before projection.
- **Trigonal orientation note**: Standard ITVolA point-group diagrams orient trigonal groups (`3`, `-3`, `32`, `3m`, `-3m`) with their 3-fold axis vertical at the centre of the disc $(0, 0)$. Because crystalminer builds trigonal worlds on a cubic voxel grid with the 3-fold axis running along the **`[111]` cube body diagonal**, projecting along world vertical places the 3-fold symbol at $(u, v) = \bigl(\tfrac{1}{\sqrt{3}+1}, \tfrac{1}{\sqrt{3}+1}\bigr) \approx (0.366, 0.366)$—directly matching the player's north-facing compass view of the diagonal axis inside `Diagonal Cube` and `Bar-Three Room`.

---

## 7. Atomic crystal structures and MPContribs voxelization

### 7.1 Gallery 3 block-scale crystal models (`structures.lua`)

Gallery 3 constructs six canonical cubic crystal structures on closed integer grids $[0, n]^3$ (`T.model(kind, n)`), verified for nearest-neighbour coordination counts (`T.coordination`) and point/site symmetry in `tests/test_museum.lua` and `tests/test_science.lua`:

| Exhibit | Formula | Space group | Bravais lattice | Grid cell ($a_{\text{grid}}$) | Cutout $[0, n]^3$ | Nearest-neighbour coordination |
|---|---|---|---|---:|---|
| Copper | $\text{Cu}$ | $Fm\bar{3}m$ | Face-centred cubic ($F$) | 2 | $n = 6$ ($3^3$ cells) | $12$ $\text{Cu}$ at $d = \sqrt{2}$ |
| Alpha-iron | $\alpha\text{-Fe}$ | $Im\bar{3}m$ | Body-centred cubic ($I$) | 2 | $n = 6$ ($3^3$ cells) | $8$ $\text{Fe}$ at $d = \sqrt{3}$ |
| Rock salt | $\text{NaCl}$ | $Fm\bar{3}m$ | Face-centred cubic ($F$) | 2 | $n = 6$ ($3^3$ cells) | $6$ $\text{Cl}^-$ around $\text{Na}^+$ at $d = 1$ (octahedral) |
| Caesium chloride | $\text{CsCl}$ | $Pm\bar{3}m$ | **Primitive cubic ($P$)** | 2 | $n = 6$ ($3^3$ cells) | $8$ $\text{Cl}^-$ around $\text{Cs}^+$ at $d = \sqrt{3}$ (cubic) |
| Perovskite | $\text{SrTiO}_3$ | $Pm\bar{3}m$ | Primitive cubic ($P$) | 2 | $n = 6$ ($3^3$ cells) | $6$ $\text{O}^{2-}$ around $\text{Ti}^{4+}$ at $d = 1$ (octahedron); $12$ $\text{O}^{2-}$ around $\text{Sr}^{2+}$ at $d = \sqrt{2}$ |
| Diamond | $\text{C}$ | $Fd\bar{3}m$ | Face-centred cubic ($F$) | 4 | $n = 8$ ($2^3$ cells) | $4$ $\text{C}$ at $d = \sqrt{3}$ (tetrahedral, site symmetry $\bar{4}3m$) |

### 7.2 MPContribs crystal exhibits (`exhibit_live.lua`, `data/mpcontribs/`)

The six Portal Hall exhibit rooms (`exhibit_1`–`exhibit_6`) and their Gallery 2 particle holograms use a deterministic voxelization pipeline (`mods/crystalminer/exhibit_live.lua` and `tools/make_exhibit_data.py`). In default offline mode (`crystalminer.live_exhibits = false`), rooms display three bundled CC BY 4.0 Materials Project / MPContribs records (Jain et al., 2013; Huck et al., 2016) from `data/mpcontribs/` (`CaTiO3` `61ee26ff6b5f3ffa9e3b0d18`, `SrTiO3` `602ec159388c44668e267444`, and `MgMn4O8-0` `5f1d4a5dea67c7d47f01af7c`; see [`../../LICENSE.media`](../../LICENSE.media)).

Pipeline specification:
1. **Validation and bulk filtering (`M.prepare`, `M.is_bulk`)**:
   - Requires positive finite cell lengths $(a, b, c)$, angles $\alpha, \beta, \gamma \in (0^\circ, 180^\circ)$, non-degenerate $3 \times 3$ lattice matrix ($|\det \mathbf{M}| > 10^{-9}$), `1..120` sites (`MAX_SITES = 120`), ordered full occupancy (`#species == 1`, `occu == 1`, rejecting disordered/partial-occupancy sites), and elements in $Z = 1..96$ (`exhibit_elements.lua`).
   - **Bulk filter**: Along each fractional axis $i \in \{1, 2, 3\}$, computes the maximum gap between sorted wrapped fractional coordinates multiplied by lattice length $L_i$; rejects structures with any gap $> 6.0\text{ Å}$ (`MAX_GAP = 6`), filtering out 2D slabs, molecules-in-a-box, and vacuum surfaces.
2. **Half-open `[0, 1)^3` unit cell and `0.7 Å` voxel quantization (`M.convert`)**:
   - Wraps every fractional site coordinate into $[0, 1)^3$ via $f \mapsto f - \lfloor f \rfloor$ (retaining exactly one periodic representative per unit cell and omitting upper-face duplicates at $f = 1$), transforms to Cartesian coordinates $\mathbf{p} = f_1 \mathbf{a} + f_2 \mathbf{b} + f_3 \mathbf{c}$, and quantizes relative to the minimum corner onto a **`0.7 Å` cubic voxel grid** (`BLOCK_ANGSTROM = 0.7`):
     $$\mathbf{g} = \left\lfloor \frac{\mathbf{p} - \mathbf{p}_{\min}}{0.7\text{ Å}} + \frac{1}{2} \right\rfloor$$
   - Rejects any candidate where two distinct atoms quantize onto the same `0.7 Å` grid cell, where the horizontal footprint exceeds $17 \times 17$ blocks (`fp + 2 > 19`), or where vertical height exceeds `24` blocks.
3. **Covalent-radius bonding heuristic (`make_geometry`)**:
   - Uses Jmol hex colours (from ASE `jmol_colors`) and single-bond covalent radii $r$ from Cordero et al. (2008) (`mods/crystalminer/exhibit_elements.lua`).
   - Across all $3 \times 3 \times 3$ periodic neighbour cell images (`s1, s2, s3 in -1..1`), draws white bond marker lines between non-anions and `ANIONS` (`O, S, Se, Te, F, Cl, Br, I, N`) whenever Euclidean distance $d < 1.25(r_1 + r_2)$. When `anion_count == 0` (e.g. intermetallics), connects heteronuclear pairs ($Z_i \ne Z_j$) satisfying $d < 1.25(r_1 + r_2)$, requiring `#bonds >= 1` and `#bonds + #cell <= 600`.
4. **Chemical formula formatting and diversity deduplication (`M.display_formula`, `M.similar`)**:
   - Reduces stoichiometry counts by their greatest common divisor, omits `1` subscripts, uses **IUPAC Hill order** (`C`, `H`, then alphabetical) when both carbon and hydrogen are present, and otherwise sorts elements by ascending **Pauling electronegativity** (`M.ELECTRONEGATIVITY`, cations before anions: `CaTiO3`, `SrTiO3`, `MgMn4O8`).
   - Room selection excludes candidates matching either the reduced formula or anonymous reduced stoichiometry (e.g. `1,1,3-3` for any $ABX_3$ perovskite) of other occupied exhibit rooms.

---

## 8. Real-world curriculum examples and primary sources

The table below provides authoritative crystallographic, chemical, and mathematical references for all 21 real-world examples (`mods/crystalminer/guides.lua`) and museum mineral sculptures (`mods/crystalminer/sculptures.lua`):

| World / Museum item | Symmetry taught | Real-world example | Primary / authoritative reference |
|---|---|---|---|
| **Mirror Plaza** | Point group `m` ($C_s$) | Methanol ($\text{CH}_3\text{OH}$, staggered conformation) | Herzberg (1966), *Electronic Spectra and Electronic Structure of Polyatomic Molecules*, Ch. I & Appendix |
| **Twofold Yard** | Point group `2` ($C_2$) | Hydrogen peroxide ($\text{H}_2\text{O}_2$, non-planar skew conformation) | Busing & Levy (1965), *J. Chem. Phys.* 42, 3054–3059; Herzberg (1966) |
| **Fourfold Tower** | Crystal class `4` | Pinnoite ($\text{MgB}_2\text{O(OH)}_6$, space group $P4_2$) | Paton & MacDonald (1957), *Acta Cryst.* 10, 653–656; Anthony et al. (1990–2003), *Handbook of Mineralogy* |
| **Inversion Core** | Crystal class `-1` | Kyanite ($\text{Al}_2\text{SiO}_5$, space group $P\bar{1}$) | Burnham (1963), *Z. Kristallogr.* 118, 337–360; Anthony et al. (1990–2003) |
| **Translation Hall** | Space group `P1` (lattice translation) | Unit-cell translational periodicity (e.g. halite crystal lattice) | Bragg (1913), *Proc. R. Soc. Lond. A* 89, 248–277; Aroyo (2016) |
| **Twin Mirrors** | Point group `mm2` ($C_{2v}$) | Water molecule ($\text{H}_2\text{O}$) | Herzberg (1966), *Molecular Spectra and Molecular Structure, Vol. III* |
| **Monoclinic Cube** | Crystal class `2/m` | Gypsum ($\text{CaSO}_4\cdot 2\text{H}_2\text{O}$, space group $C2/c$) | Wooster (1936), *Z. Kristallogr.* 94, 375–396; Anthony et al. (1990–2003) |
| **Square Court** | Point group `4mm` ($C_{4v}$) | Bromine pentafluoride ($\text{BrF}_5$, square pyramidal) | Burbank & Bensey (1957), *J. Chem. Phys.* 27, 982–983; Herzberg (1966) |
| **Orthorhombic Cube** | Crystal class `mmm` | Olivine / forsterite ($\text{Mg}_2\text{SiO}_4$, space group $Pbnm$ / $Pnma$) | Bragg & Brown (1926), *Z. Kristallogr.* 63, 538–556; Anthony et al. (1990–2003) |
| **Diagonal Cube** | Point group `3` ($C_3$ subgroups) | Methane ($\text{CH}_4$, $T_d = \bar{4}3m$: four 3-fold axes along C–H bonds) | Herzberg (1966), *Molecular Spectra and Molecular Structure, Vol. III* |
| **Rotoinversion Room** | `-4` axis (in class `-42m`) | Chalcopyrite ($\text{CuFeS}_2$, space group $I\bar{4}2d$, crystal class $\bar{4}2m$) | Pauling & Brockway (1932), *Z. Kristallogr.* 82, 188–194; Anthony et al. (1990–2003) |
| **Bar-Three Room** | Crystal class `-3` | Dolomite ($\text{CaMg(CO}_3)_2$, space group $R\bar{3}$) | Wasastjerna (1924), *Soc. Sci. Fenn. Comm. Phys.-Math.* 2(14), 1–14; Anthony et al. (1990–2003) |
| **Kaleidoscope** | Crystal class `m-3m` | Halite ($\text{NaCl}$, $Fm\bar{3}m$, cubic cleavage and habit) | Bragg (1913), *Proc. R. Soc. Lond. A* 89, 248–277 |
| **Impossible Room** | Hexagonal lattice & restriction | Ice Ih snowflakes ($P6_3/mmc$, hexagonal prism/dendrite symmetry); icosahedral quasicrystals (Gallery 2 `1982`) | Barnes (1929), *Proc. R. Soc. Lond. A* 125, 670–693; Shechtman et al. (1984), *Phys. Rev. Lett.* 53, 1951–1953 |
| **Screw Hall** | Space group `P2_1` ($2_1$ screw) | Sucrose ($P2_1$); prevalence of $P2_1 2_1 2_1$ (~30%) among chiral protein crystals | Brown & Levy (1973), *Acta Cryst. B* 29, 790–797; Wukovitz & Yeates (1995), *Nat. Struct. Biol.* 2, 1062–1067 |
| **Glide Hall** | Space group `Pa` (glide plane) | Footprints along a straight walking track (1D/2D glide reflection) | Grünbaum & Shephard (1987), *Tilings and Patterns*; Aroyo (2016) |
| **Spiral Tower** | Space group `P4_1` ($4_1$ vs. $4_3$) | Tetragonal hen egg-white lysozyme ($P4_3 2_1 2$); enantiomorphic $3_1$/$3_2$ quartz | Blake et al. (1965), *Nature* 206, 757–761; Aroyo (2016) |
| **Mirror Tiles** | Plane group `pmm` | Unstaggered stack-bond rectangular brickwork | Grünbaum & Shephard (1987), *Tilings and Patterns*; Schattschneider (1978), *Am. Math. Mon.* 85, 439–450 |
| **Glide Tiles** | Plane group `pgg` | Herringbone parquet tiling of congruent rectangles | Grünbaum & Shephard (1987), *Tilings and Patterns*; Schattschneider (1978) |
| **Pinwheel Tiles** | Plane group `p4` | Two-square Pythagorean (pinwheel) tiling | Grünbaum & Shephard (1987), *Tilings and Patterns*, Ch. 2 |
| **Weave Tiles** | Plane group `p4g` | M. C. Escher's symmetry drawing No. 45 (*Angels and Devils*) | Schattschneider (2004), *M. C. Escher: Visions of Symmetry* (2nd ed.) |
| **Museum sculptures** | `Fm-3m` fluorite octahedron; `Pa-3` (`m-3`) striated pyrite cube | Haüy's *molécules intégrantes* stepped octahedron; fluorite $\{111\}$ cleavage; pyrite $\{100\}$ cube-face striations | Haüy (1784), *Essai d'une théorie sur la structure des cristaux*; Bragg (1914), *Proc. R. Soc. Lond. A* 89, 468–489 (pyrite & fluorite) |

---

## 9. Summary of deliberate pedagogical simplifications and scientific caveats

| Subsystem & code location | Pedagogical simplification | Scientific caveat and how crystalminer addresses it |
|---|---|---|
| **Cubic voxel lattice** (`symmetry.lua:335-340, 381-414, 481-499`; `init.lua:2179-2185`) | Live voxel building is restricted to the 25 cubic-grid point groups (subgroups of $m\bar{3}m$) and 12 orthogonal/oblique plane groups; trigonal $3$/$\bar{3}$ axes run along `[111]`. | 7 hexagonal point groups and 5 hexagonal/trigonal plane groups require a $120^\circ$ lattice and cannot map $\mathbb{Z}^3$ to $\mathbb{Z}^3$; trigonal crystals are also frequently indexed on hexagonal axes with $c$ vertical. Taught explicitly in `Impossible Room`, the `1830` Hessel panel, and `/symmetry` feedback. |
| **Periodic supercells & torus wrap-around** (`symmetry.lua:100-102, 588-610`; `elements.lua:96-116`; `init.lua:1176`) | Models space groups (`P1`, `P2_1`, `Pa`, `P4_1`) and plane groups (`pmm`, `pgg`, `p4`, `p4g`) on finite $2\times$–$6\times$ supercells with periodic wrap-around (`modulo`), drawing orange unit-cell wireframes and projecting the crystal class (`S.linear_parts`) in the stereogram. | True space/plane groups act on infinite $\mathbb{R}^3$/$\mathbb{R}^2$ lattices and generate interleaved symmetry elements at half-cell offsets (e.g., multiple $2_1$ axes per unit cell, or coexisting mirrors and glides in `p4g`). Guides note infinite repetition in real crystals, and HUD captions label periodic stereograms *"the crystal class of `<symbol>`"*. |
| **Finite-cluster `/whatsymmetry` detection** (`symmetry.lua:642-674`; `init.lua:2119-2125`) | `/whatsymmetry` tests the 48 operations of $m\bar{3}m$ about the 3D bounding-box centre of placed blocks. | Truncation to a finite supercell breaks translational/screw/glide symmetry (often reporting `1` in space-group halls), and 1-block-thick Pattern Garden layers (`cell[2] = 1`) acquire a 3D horizontal mid-plane mirror $Y \to -Y$ (`p4` $\to$ `4/m`, `pgg` $\to$ `2/m`). `/whatsymmetry` prints an explicit note whenever `region.cell` is non-nil. |
| **World-vertical stereogram orientation** (`stereo.lua:29-32, 42-111`) | Projects all stereograms along world vertical (`+Y` = crystal `+z`) and omits a central symbol for isolated `-1` (shown instead by antipodal above/below pole pairs). | In standard ITVolA diagrams on hexagonal axes, trigonal `3`/`-3` poles lie at the disc centre $(0,0)$, whereas `[111]` projects to $(0.366, 0.366)$ here so the diagram aligns directly with the player's compass view of the room. |
| **Closed $[0, n]^3$ Gallery 3 cutouts & uniform atom blocks** (`structures.lua:12-54`; `cell_picture` in `tools/make_figures.py:322-323`) | Builds `Cu`, `Fe`, `NaCl`, `CsCl`, `SrTiO3`, and `C` on $[0, n]^3$ inclusive boundaries using identical $1 \times 1 \times 1$ cubes for every atomic species. | Real atomic and ionic radii vary across species; inclusive $[0, n]^3$ faces include upper-boundary corner/face atoms (altering raw block counts relative to bulk stoichiometry, explained on unit-cell figures) and give the $n = 8$ finite diamond cutout point group `-43m` about its central carbon within space group `Fd-3m` (explained in `content.lua:302`). |
| **Stepped mineral habit sculptures** (`sculptures.lua:10-28, 135-141`; `lobby.lua:309-340`) | Models fluorite's $\{111\}$ octahedron via Manhattan-norm voxel steps ($|x|+|y|+|z| \le r$) and pyrite as an ungrooved $3 \times 3 \times 3$ cube. | Macroscopic crystal faces are atomically flat; pyrite ($\text{FeS}_2$, $Pa\bar{3}$) exhibits alternating `[100]` cube-face striations reducing morphological class from `m-3m` to `m-3`. Connected directly to Haüy's historical stepped-cube theory, and `sculptures.lua` omits `m-3m` on pyrite while explaining its face grooves. |
| **MPContribs `0.7 Å` `[0,1)^3` discretization & heteronuclear bonding** (`exhibit_live.lua:7-13, 103-135, 393-449`; `hologram.lua:49`) | Wraps fractional sites into half-open $[0, 1)^3$, rounds Cartesian coordinates to a `0.7 Å` cubic grid, and draws bonds where $d < 1.25(r_1 + r_2)$ (Cordero 2008 radii) between non-anions and `ANIONS` (or heteronuclear pairs when `anion_count == 0`). | `0.7 Å` rounding perturbs exact interatomic angles/lengths; $[0, 1)^3$ omits upper-face periodic duplicate atoms ($f = 1$); heteronuclear/anion bonding excludes pure elemental crystals (`#bonds < 1`), omits homonuclear anion dimers (e.g. $[\text{S}_2]^{2-}$ in $\text{FeS}_2$) or $\text{C–C}$ bonds in oxy-organics, and draws long 12-coordinate $\text{Ca–O}$ / $\text{Sr–O}$ contacts in perovskites. Hologram plaques (`hologram.lua:49`) explicitly state `"1:%.1f of room model"`. |

---

## 10. Core bibliography

- Aroyo, M. I. (Ed.). (2016). *International Tables for Crystallography, Volume A: Space-Group Symmetry* (6th ed.). Wiley / International Union of Crystallography. https://doi.org/10.1107/97809553602060000114
- Blake, C. C. F., Koenig, D. F., Mair, G. A., North, A. C. T., Phillips, D. C., & Sarma, V. R. (1965). Structure of hen egg-white lysozyme: A three-dimensional Fourier synthesis at 2 Å resolution. *Nature*, 206, 757–761.
- Bragg, W. L. (1913). The structure of some crystals as indicated by their diffraction of X-rays. *Proceedings of the Royal Society of London A*, 89(610), 248–277.
- Bragg, W. L. (1914). The analysis of crystals by the X-ray spectrometer. *Proceedings of the Royal Society of London A*, 89(613), 468–489.
- Brown, G. M., & Levy, H. A. (1973). Further refinement of the structure of sucrose based on neutron-diffraction data. *Acta Crystallographica Section B*, 29, 790–797.
- Cordero, B., Gómez, V., Platero-Prats, A. E., Revés, M., Echeverría, J., Cremades, E., Barragán, F., & Alvarez, S. (2008). Covalent radii revisited. *Dalton Transactions*, 2008(21), 2832–2838. https://doi.org/10.1039/B801115J
- Graw, N., & Stalke, D. (2022). Tangible symmetry elements and space-group models to guide from molecular to solid-state composition. *Journal of Applied Crystallography*, 55(1), 144–148. https://doi.org/10.1107/S1600576721012218
- Grünbaum, B., & Shephard, G. C. (1987). *Tilings and Patterns*. W. H. Freeman.
- Herzberg, G. (1966). *Molecular Spectra and Molecular Structure, Vol. III: Electronic Spectra and Electronic Structure of Polyatomic Molecules*. Van Nostrand.
- Huck, P., Gunter, D., Cholia, S., Winston, D., N'Diaye, A. T., & Persson, K. A. (2016). User applications driven by the community contribution framework MPContribs in the Materials Project. *Concurrency and Computation: Practice and Experience*, 28(7), 1982–1993. https://doi.org/10.1002/cpe.3698
- Jain, A., Ong, S. P., Hautier, G., Chen, W., Richards, W. D., Dacek, S., Cholia, S., Gunter, D., Skinner, D., Ceder, G., & Persson, K. A. (2013). Commentary: The Materials Project: A materials genome approach to accelerating materials innovation. *APL Materials*, 1(1), 011002. https://doi.org/10.1063/1.4812323
- Schattschneider, D. (1978). The plane symmetry groups: Their recognition and notation. *The American Mathematical Monthly*, 85(6), 439–450.
- Schattschneider, D. (2004). *M. C. Escher: Visions of Symmetry* (2nd ed.). Harry N. Abrams.
- Shechtman, D., Blech, I., Gratias, D., & Cahn, J. W. (1984). Metallic phase with long-range orientational order and no translational symmetry. *Physical Review Letters*, 53(20), 1951–1953. https://doi.org/10.1103/PhysRevLett.53.1951
- Wukovitz, S. W., & Yeates, T. O. (1995). Why protein crystals favour some space-groups over others. *Nature Structural Biology*, 2(12), 1062–1067.
