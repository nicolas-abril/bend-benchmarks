(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's nucleic/nucleic.ml (OCamlPro/operf-micro @ 037f56c493): its
   code is copied below with every float literal read as a float32
   ((of_string "...")); the check and the registration are left out and a
   driver added.
   Licence: the copied code is INRIA's, under the Q Public License 1.0
   (LICENSES/ocaml-QPL-1.0; distributed here as a separate file beside the
   unchanged nucleic.ml); the driver MIT (LICENSES/this-repo-MIT).
   Build, beside ../f32.ml:
     ocamlfind ocamlopt -I .. ../f32.ml nucleic_f32.ml -o nucleic_f32
   Its output, with no arguments, is operf-micro/nucleic/expected.txt.

   changed for nicolas-abril/bend-benchmarks: every float operation in single
   precision (open F32, see ../f32.ml), as the Bend port computes in F32; the
   driver runs the pseudoknot search 80 times per command-line word and
   prints the number of solutions (50, as in double), the most distant atom
   (33.797596; operf-micro checks 33.7976 within 1e-4) and the sum over the
   runs. *)

open F32

(* Use floating-point arithmetic *)


(* -- MATH UTILITIES --------------------------------------------------------*)

let constant_pi        =  (of_string "3.14159265358979323846")
let constant_minus_pi  = (of_string "-3.14159265358979323846")
let constant_pi2       =  (of_string "1.57079632679489661923")
let constant_minus_pi2 = (of_string "-1.57079632679489661923")

(* -- POINTS ----------------------------------------------------------------*)

type pt = { x : float; y : float; z : float }

let
pt_sub p1 p2
  = { x = p1.x -. p2.x; y = p1.y -. p2.y; z = p1.z -. p2.z }

let
pt_dist p1 p2
  = let dx = p1.x -. p2.x
    and dy = p1.y -. p2.y
    and dz = p1.z -. p2.z
    in
      sqrt ((dx *. dx) +. (dy *. dy) +. (dz *. dz))

let
pt_phi p
  = let b = atan2 p.x p.z
    in
      atan2 ((cos b) *. p.z +. (sin b) *. p.x) p.y

let
pt_theta p
  =  atan2 p.x p.z

(* -- COORDINATE TRANSFORMATIONS --------------------------------------------*)

(*
   The notation for the transformations follows "Paul, R.P. (1981) Robot
   Manipulators.  MIT Press." with the exception that our transformation
   matrices don't have the perspective terms and are the transpose of
   Paul's one.  See also "M\"antyl\"a, M. (1985) An Introduction to
   Solid Modeling, Computer Science Press" Appendix A.

   The components of a transformation matrix are named like this:

    a  b  c
    d  e  f
    g  h  i
   tx ty tz

   The components tx, ty, and tz are the translation vector.
*)

type tfo =
  {a: float;   b: float;   c: float;
   d: float;   e: float;   f: float;
   g: float;   h: float;   i: float;
   tx: float;  ty: float;  tz: float}

let tfo_id =
  {a=(of_string "1.0"); b=(of_string "0.0"); c=(of_string "0.0");
   d=(of_string "0.0"); e=(of_string "1.0"); f=(of_string "0.0");
   g=(of_string "0.0"); h=(of_string "0.0"); i=(of_string "1.0");
   tx=(of_string "0.0"); ty=(of_string "0.0"); tz=(of_string "0.0")}

(*
   The function "tfo-apply" multiplies a transformation matrix, tfo, by a
   point vector, p.  The result is a new point.
*)

let
tfo_apply t p
  = { x = ((p.x *. t.a) +. (p.y *. t.d) +. (p.z *. t.g) +. t.tx);
      y = ((p.x *. t.b) +. (p.y *. t.e) +. (p.z *. t.h) +. t.ty);
      z = ((p.x *. t.c) +. (p.y *. t.f) +. (p.z *. t.i) +. t.tz) }

(*
   The function "tfo-combine" multiplies two transformation matrices A and B.
   The result is a new matrix which cumulates the transformations described
   by A and B.
*)

let
tfo_combine a b =
(* <HAND_CSE> *)
  (* Hand elimination of common subexpressions.
     Assumes lots of float registers (32 is perfect, 16 still OK).
     Loses on the I386, of course. *)
  let a_a = a.a  and a_b = a.b  and a_c = a.c  and a_d = a.d
  and a_e = a.e  and a_f = a.f  and a_g = a.g  and a_h = a.h
  and a_i = a.i  and a_tx = a.tx  and a_ty = a.ty  and a_tz = a.tz
  and b_a = b.a  and b_b = b.b  and b_c = b.c  and b_d = b.d
  and b_e = b.e  and b_f = b.f  and b_g = b.g  and b_h = b.h
  and b_i = b.i  and b_tx = b.tx  and b_ty = b.ty  and b_tz = b.tz in
    { a = ((a_a *. b_a) +. (a_b *. b_d) +. (a_c *. b_g));
      b = ((a_a *. b_b) +. (a_b *. b_e) +. (a_c *. b_h));
      c = ((a_a *. b_c) +. (a_b *. b_f) +. (a_c *. b_i));
      d = ((a_d *. b_a) +. (a_e *. b_d) +. (a_f *. b_g));
      e = ((a_d *. b_b) +. (a_e *. b_e) +. (a_f *. b_h));
      f = ((a_d *. b_c) +. (a_e *. b_f) +. (a_f *. b_i));
      g = ((a_g *. b_a) +. (a_h *. b_d) +. (a_i *. b_g));
      h = ((a_g *. b_b) +. (a_h *. b_e) +. (a_i *. b_h));
      i = ((a_g *. b_c) +. (a_h *. b_f) +. (a_i *. b_i));
      tx = ((a_tx *. b_a) +. (a_ty *. b_d) +. (a_tz *. b_g) +. b_tx);
      ty = ((a_tx *. b_b) +. (a_ty *. b_e) +. (a_tz *. b_h) +. b_ty);
      tz = ((a_tx *. b_c) +. (a_ty *. b_f) +. (a_tz *. b_i) +. b_tz)
    }
(* </HAND_CSE> *)
 (* Original without CSE *)
(* <NO_CSE> *) (***
    { a = ((a.a *. b.a) +. (a.b *. b.d) +. (a.c *. b.g));
      b = ((a.a *. b.b) +. (a.b *. b.e) +. (a.c *. b.h));
      c = ((a.a *. b.c) +. (a.b *. b.f) +. (a.c *. b.i));
      d = ((a.d *. b.a) +. (a.e *. b.d) +. (a.f *. b.g));
      e = ((a.d *. b.b) +. (a.e *. b.e) +. (a.f *. b.h));
      f = ((a.d *. b.c) +. (a.e *. b.f) +. (a.f *. b.i));
      g = ((a.g *. b.a) +. (a.h *. b.d) +. (a.i *. b.g));
      h = ((a.g *. b.b) +. (a.h *. b.e) +. (a.i *. b.h));
      i = ((a.g *. b.c) +. (a.h *. b.f) +. (a.i *. b.i));
      tx = ((a.tx *. b.a) +. (a.ty *. b.d) +. (a.tz *. b.g) +. b.tx);
      ty = ((a.tx *. b.b) +. (a.ty *. b.e) +. (a.tz *. b.h) +. b.ty);
      tz = ((a.tx *. b.c) +. (a.ty *. b.f) +. (a.tz *. b.i) +. b.tz)
    }
  ***) (* </NO_CSE> *)

(*
   The function "tfo-inv-ortho" computes the inverse of a homogeneous
   transformation matrix.
*)

let
tfo_inv_ortho t =
  { a = t.a; b = t.d; c = t.g;
    d = t.b; e = t.e; f = t.h;
    g = t.c; h = t.f; i = t.i;
    tx = (-.((t.a *. t.tx) +. (t.b *. t.ty) +. (t.c *. t.tz)));
    ty = (-.((t.d *. t.tx) +. (t.e *. t.ty) +. (t.f *. t.tz)));
    tz = (-.((t.g *. t.tx) +. (t.h *. t.ty) +. (t.i *. t.tz)))
  }

(*
   Given three points p1, p2, and p3, the function "tfo-align" computes
   a transformation matrix such that point p1 gets mapped to (0,0,0), p2 gets
   mapped to the Y axis and p3 gets mapped to the YZ plane.
*)

let
tfo_align p1 p2 p3
  = let x31 = p3.x -. p1.x in
    let y31 = p3.y -. p1.y in
    let z31 = p3.z -. p1.z in
    let rotpy = pt_sub p2 p1 in
    let phi = pt_phi rotpy in
    let theta = pt_theta rotpy in
    let sinp = sin phi in
    let sint = sin theta in
    let cosp = cos phi in
    let cost = cos theta in
    let sinpsint = sinp *. sint in
    let sinpcost = sinp *. cost in
    let cospsint = cosp *. sint in
    let cospcost = cosp *. cost in
    let rotpz =
      { x = ((cost *. x31) -. (sint *. z31));
        y = ((sinpsint *. x31) +. (cosp *. y31) +. (sinpcost *. z31));
        z = ((cospsint *. x31) +. (-.(sinp *. y31)) +. (cospcost *. z31)) } in
    let rho = pt_theta rotpz in
    let cosr = cos rho in
    let sinr = sin rho in
    let x = (-.(p1.x *. cost)) +. (p1.z *. sint) in
    let y = ((-.(p1.x *. sinpsint)) -. (p1.y *. cosp)) -. (p1.z *. sinpcost) in
    let z = ((-.(p1.x *. cospsint) +. (p1.y *. sinp))) -. (p1.z *. cospcost) in
      { a = ((cost *. cosr) -. (cospsint *. sinr));
        b = sinpsint;
        c = ((cost *. sinr) +. (cospsint *. cosr));
        d = (sinp *. sinr);
        e = cosp;
        f = (-.(sinp *. cosr));
        g = ((-.(sint *. cosr)) -. (cospcost *. sinr));
        h = sinpcost;
        i = ((-.(sint *. sinr) +. (cospcost *. cosr)));
        tx = ((x *. cosr) -. (z *. sinr));
        ty = y;
        tz = ((x *. sinr +. (z *. cosr)))
      }

(* -- NUCLEIC ACID CONFORMATIONS DATA BASE ----------------------------------*)

(*
   Numbering of atoms follows the paper:

   IUPAC-IUB Joint Commission on Biochemical Nomenclature (JCBN)
   (1983) Abbreviations and Symbols for the Description of
   Conformations of Polynucleotide Chains.  Eur. J. Biochem 131,
   9-15.
*)

(* Define remaining atoms for each nucleotide type. *)

type nuc_specific =
  A of pt*pt*pt*pt*pt*pt*pt*pt
| C of pt*pt*pt*pt*pt*pt
| G of pt*pt*pt*pt*pt*pt*pt*pt*pt
| U of pt*pt*pt*pt*pt

(*
   A n6 n7 n9 c8 h2 h61 h62 h8
   C n4 o2 h41 h42 h5 h6
   G n2 n7 n9 c8 o6 h1 h21 h22 h8
   U o2 o4 h3 h5 h6
*)

(* Define part common to all 4 nucleotide types. *)

type nuc =
  N of tfo*tfo*tfo*tfo*
       pt*pt*pt*pt*pt*pt*pt*pt*pt*pt*pt*pt*
       pt*pt*pt*pt*pt*pt*pt*pt*pt*pt*pt*pt*
       pt*nuc_specific

(*
    dgf_base_tfo  ; defines the standard position for wc and wc_dumas
    p_o3'_275_tfo ; defines the standard position for the connect function
    p_o3'_180_tfo
    p_o3'_60_tfo
    p o1p o2p o5' c5' h5' h5'' c4' h4' o4' c1' h1' c2' h2'' o2' h2' c3'
    h3' o3' n1 n3 c2 c4 c5 c6
*)

let is_A = function
     N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
      p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
      c3',h3',o3',n1,n3,c2,c4,c5,c6,A(_,_,_,_,_,_,_,_)) -> true
   | _ -> false

let is_C = function
     N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
      p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
      c3',h3',o3',n1,n3,c2,c4,c5,c6,C(_,_,_,_,_,_)) -> true
  | _ -> false

let is_G = function
     N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
      p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
      c3',h3',o3',n1,n3,c2,c4,c5,c6,G(_,_,_,_,_,_,_,_,_)) -> true
  | _ -> false

let
nuc_C1'
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = c1'

let
nuc_C2
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = c2

let
nuc_C3'
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = c3'

let
nuc_C4
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = c4

let
nuc_C4'
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = c4'

let
nuc_N1
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = n1

let
nuc_O3'
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = o3'

let
nuc_P
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = p

let
nuc_dgf_base_tfo
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = dgf_base_tfo

let
nuc_p_o3'_180_tfo
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = p_o3'_180_tfo

let
nuc_p_o3'_275_tfo
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = p_o3'_275_tfo

let
nuc_p_o3'_60_tfo
(N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,_))
  = p_o3'_60_tfo

let
rA_N9 = function
| (N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
     p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
     c3',h3',o3',n1,n3,c2,c4,c5,c6,A (n6,n7,n9,c8,h2,h61,h62,h8))) -> n9
| _ -> assert false


let
rG_N9   = function
| (N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
     p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
     c3',h3',o3',n1,n3,c2,c4,c5,c6,G (n2,n7,n9,c8,o6,h1,h21,h22,h8))) -> n9
| _ -> assert false

(* Database of nucleotide conformations: *)

let rA
  = N(
      {    a= (of_string "-0.0018"); b= (of_string "-0.8207"); c=(of_string "0.5714"); (* dgf_base_tfo *)
           d=(of_string "0.2679"); e= (of_string "-0.5509"); f= (of_string "-0.7904");
           g=(of_string "0.9634"); h=(of_string "0.1517"); i=(of_string "0.2209");
           tx=(of_string "0.0073"); ty=(of_string "8.4030"); tz=(of_string "0.6232") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "5.4550"); y = (of_string "8.2120"); z = (of_string "-2.8810") }, (* C5'  *)
      { x = (of_string "5.4546"); y = (of_string "8.8508"); z = (of_string "-1.9978") }, (* H5'  *)
      { x = (of_string "5.7588"); y = (of_string "8.6625"); z = (of_string "-3.8259") }, (* H5'' *)
      { x = (of_string "6.4970"); y = (of_string "7.1480"); z = (of_string "-2.5980") }, (* C4'  *)
      { x = (of_string "7.4896"); y = (of_string "7.5919"); z = (of_string "-2.5214") }, (* H4'  *)
      { x = (of_string "6.1630"); y = (of_string "6.4860"); z = (of_string "-1.3440") }, (* O4'  *)
      { x = (of_string "6.5400"); y = (of_string "5.1200"); z = (of_string "-1.4190") }, (* C1'  *)
      { x = (of_string "7.2763"); y = (of_string "4.9681"); z = (of_string "-0.6297") }, (* H1'  *)
      { x = (of_string "7.1940"); y = (of_string "4.8830"); z = (of_string "-2.7770") }, (* C2'  *)
      { x = (of_string "6.8667"); y = (of_string "3.9183"); z = (of_string "-3.1647") }, (* H2'' *)
      { x = (of_string "8.5860"); y = (of_string "5.0910"); z = (of_string "-2.6140") }, (* O2'  *)
      { x = (of_string "8.9510"); y = (of_string "4.7626"); z = (of_string "-1.7890") }, (* H2'  *)
      { x = (of_string "6.5720"); y = (of_string "6.0040"); z = (of_string "-3.6090") }, (* C3'  *)
      { x = (of_string "5.5636"); y = (of_string "5.7066"); z = (of_string "-3.8966") }, (* H3'  *)
      { x = (of_string "7.3801"); y = (of_string "6.3562"); z = (of_string "-4.7350") }, (* O3'  *)
      { x = (of_string "4.7150"); y = (of_string "0.4910"); z = (of_string "-0.1360") }, (* N1   *)
      { x = (of_string "6.3490"); y = (of_string "2.1730"); z = (of_string "-0.6020") }, (* N3   *)
      { x = (of_string "5.9530"); y = (of_string "0.9650"); z = (of_string "-0.2670") }, (* C2   *)
      { x = (of_string "5.2900"); y = (of_string "2.9790"); z = (of_string "-0.8260") }, (* C4   *)
      { x = (of_string "3.9720"); y = (of_string "2.6390"); z = (of_string "-0.7330") }, (* C5   *)
      { x = (of_string "3.6770"); y = (of_string "1.3160"); z = (of_string "-0.3660") }, (* C6 *)
      (A (
      { x = (of_string "2.4280"); y = (of_string "0.8450"); z = (of_string "-0.2360") }, (* N6   *)
      { x = (of_string "3.1660"); y = (of_string "3.7290"); z = (of_string "-1.0360") }, (* N7   *)
      { x = (of_string "5.3170"); y = (of_string "4.2990"); z = (of_string "-1.1930") }, (* N9   *)
      { x = (of_string "4.0100"); y = (of_string "4.6780"); z = (of_string "-1.2990") }, (* C8   *)
      { x = (of_string "6.6890"); y = (of_string "0.1903"); z = (of_string "-0.0518") }, (* H2   *)
      { x = (of_string "1.6470"); y = (of_string "1.4460"); z = (of_string "-0.4040") }, (* H61  *)
      { x = (of_string "2.2780"); y = (of_string "-0.1080"); z = (of_string "-0.0280") }, (* H62  *)
      { x = (of_string "3.4421"); y = (of_string "5.5744"); z = (of_string "-1.5482") }) (* H8   *)
      )
    )

let rA01
  = N(
      {    a= (of_string "-0.0043"); b= (of_string "-0.8175"); c=(of_string "0.5759"); (* dgf_base_tfo *)
           d=(of_string "0.2617"); e= (of_string "-0.5567"); f= (of_string "-0.7884");
           g=(of_string "0.9651"); h=(of_string "0.1473"); i=(of_string "0.2164");
           tx=(of_string "0.0359"); ty=(of_string "8.3929"); tz=(of_string "0.5532") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "5.4352"); y = (of_string "8.2183"); z = (of_string "-2.7757") }, (* C5'  *)
      { x = (of_string "5.3830"); y = (of_string "8.7883"); z = (of_string "-1.8481") }, (* H5'  *)
      { x = (of_string "5.7729"); y = (of_string "8.7436"); z = (of_string "-3.6691") }, (* H5'' *)
      { x = (of_string "6.4830"); y = (of_string "7.1518"); z = (of_string "-2.5252") }, (* C4'  *)
      { x = (of_string "7.4749"); y = (of_string "7.5972"); z = (of_string "-2.4482") }, (* H4'  *)
      { x = (of_string "6.1626"); y = (of_string "6.4620"); z = (of_string "-1.2827") }, (* O4'  *)
      { x = (of_string "6.5431"); y = (of_string "5.0992"); z = (of_string "-1.3905") }, (* C1'  *)
      { x = (of_string "7.2871"); y = (of_string "4.9328"); z = (of_string "-0.6114") }, (* H1'  *)
      { x = (of_string "7.1852"); y = (of_string "4.8935"); z = (of_string "-2.7592") }, (* C2'  *)
      { x = (of_string "6.8573"); y = (of_string "3.9363"); z = (of_string "-3.1645") }, (* H2'' *)
      { x = (of_string "8.5780"); y = (of_string "5.1025"); z = (of_string "-2.6046") }, (* O2'  *)
      { x = (of_string "8.9516"); y = (of_string "4.7577"); z = (of_string "-1.7902") }, (* H2'  *)
      { x = (of_string "6.5522"); y = (of_string "6.0300"); z = (of_string "-3.5612") }, (* C3'  *)
      { x = (of_string "5.5420"); y = (of_string "5.7356"); z = (of_string "-3.8459") }, (* H3'  *)
      { x = (of_string "7.3487"); y = (of_string "6.4089"); z = (of_string "-4.6867") }, (* O3'  *)
      { x = (of_string "4.7442"); y = (of_string "0.4514"); z = (of_string "-0.1390") }, (* N1   *)
      { x = (of_string "6.3687"); y = (of_string "2.1459"); z = (of_string "-0.5926") }, (* N3   *)
      { x = (of_string "5.9795"); y = (of_string "0.9335"); z = (of_string "-0.2657") }, (* C2   *)
      { x = (of_string "5.3052"); y = (of_string "2.9471"); z = (of_string "-0.8125") }, (* C4   *)
      { x = (of_string "3.9891"); y = (of_string "2.5987"); z = (of_string "-0.7230") }, (* C5   *)
      { x = (of_string "3.7016"); y = (of_string "1.2717"); z = (of_string "-0.3647") }, (* C6 *)
      (A (
      { x = (of_string "2.4553"); y = (of_string "0.7925"); z = (of_string "-0.2390") }, (* N6   *)
      { x = (of_string "3.1770"); y = (of_string "3.6859"); z = (of_string "-1.0198") }, (* N7   *)
      { x = (of_string "5.3247"); y = (of_string "4.2695"); z = (of_string "-1.1710") }, (* N9   *)
      { x = (of_string "4.0156"); y = (of_string "4.6415"); z = (of_string "-1.2759") }, (* C8   *)
      { x = (of_string "6.7198"); y = (of_string "0.1618"); z = (of_string "-0.0547") }, (* H2   *)
      { x = (of_string "1.6709"); y = (of_string "1.3900"); z = (of_string "-0.4039") }, (* H61  *)
      { x = (of_string "2.3107"); y = (of_string "-0.1627"); z = (of_string "-0.0373") }, (* H62  *)
      { x = (of_string "3.4426"); y = (of_string "5.5361"); z = (of_string "-1.5199") }) (* H8   *)
      )
    )

let rA02
  = N(
      {    a=(of_string "0.5566"); b=(of_string "0.0449"); c=(of_string "0.8296"); (* dgf_base_tfo *)
           d=(of_string "0.5125"); e=(of_string "0.7673"); f= (of_string "-0.3854");
           g= (of_string "-0.6538"); h=(of_string "0.6397"); i=(of_string "0.4041");
           tx= (of_string "-9.1161"); ty= (of_string "-3.7679"); tz= (of_string "-2.9968") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "4.5778"); y = (of_string "6.6594"); z = (of_string "-4.0364") }, (* C5'  *)
      { x = (of_string "4.9220"); y = (of_string "7.1963"); z = (of_string "-4.9204") }, (* H5'  *)
      { x = (of_string "3.7996"); y = (of_string "5.9091"); z = (of_string "-4.1764") }, (* H5'' *)
      { x = (of_string "5.7873"); y = (of_string "5.8869"); z = (of_string "-3.5482") }, (* C4'  *)
      { x = (of_string "6.0405"); y = (of_string "5.0875"); z = (of_string "-4.2446") }, (* H4'  *)
      { x = (of_string "6.9135"); y = (of_string "6.8036"); z = (of_string "-3.4310") }, (* O4'  *)
      { x = (of_string "7.7293"); y = (of_string "6.4084"); z = (of_string "-2.3392") }, (* C1'  *)
      { x = (of_string "8.7078"); y = (of_string "6.1815"); z = (of_string "-2.7624") }, (* H1'  *)
      { x = (of_string "7.1305"); y = (of_string "5.1418"); z = (of_string "-1.7347") }, (* C2'  *)
      { x = (of_string "7.2040"); y = (of_string "5.1982"); z = (of_string "-0.6486") }, (* H2'' *)
      { x = (of_string "7.7417"); y = (of_string "4.0392"); z = (of_string "-2.3813") }, (* O2'  *)
      { x = (of_string "8.6785"); y = (of_string "4.1443"); z = (of_string "-2.5630") }, (* H2'  *)
      { x = (of_string "5.6666"); y = (of_string "5.2728"); z = (of_string "-2.1536") }, (* C3'  *)
      { x = (of_string "5.1747"); y = (of_string "5.9805"); z = (of_string "-1.4863") }, (* H3'  *)
      { x = (of_string "4.9997"); y = (of_string "4.0086"); z = (of_string "-2.1973") }, (* O3'  *)
      { x = (of_string "10.3245"); y = (of_string "8.5459"); z = (of_string "1.5467") }, (* N1   *)
      { x = (of_string "9.8051"); y = (of_string "6.9432"); z = (of_string "-0.1497") }, (* N3   *)
      { x = (of_string "10.5175"); y = (of_string "7.4328"); z = (of_string "0.8408") }, (* C2   *)
      { x = (of_string "8.7523"); y = (of_string "7.7422"); z = (of_string "-0.4228") }, (* C4   *)
      { x = (of_string "8.4257"); y = (of_string "8.9060"); z = (of_string "0.2099") }, (* C5   *)
      { x = (of_string "9.2665"); y = (of_string "9.3242"); z = (of_string "1.2540") }, (* C6 *)
      (A (
      { x = (of_string "9.0664"); y = (of_string "10.4462"); z = (of_string "1.9610") }, (* N6   *)
      { x = (of_string "7.2750"); y = (of_string "9.4537"); z = (of_string "-0.3428") }, (* N7   *)
      { x = (of_string "7.7962"); y = (of_string "7.5519"); z = (of_string "-1.3859") }, (* N9   *)
      { x = (of_string "6.9479"); y = (of_string "8.6157"); z = (of_string "-1.2771") }, (* C8   *)
      { x = (of_string "11.4063"); y = (of_string "6.9047"); z = (of_string "1.1859") }, (* H2   *)
      { x = (of_string "8.2845"); y = (of_string "11.0341"); z = (of_string "1.7552") }, (* H61  *)
      { x = (of_string "9.6584"); y = (of_string "10.6647"); z = (of_string "2.7198") }, (* H62  *)
      { x = (of_string "6.0430"); y = (of_string "8.9853"); z = (of_string "-1.7594") }) (* H8   *)
      )
    )
let rA03
  = N(
      {    a= (of_string "-0.5021"); b=(of_string "0.0731"); c=(of_string "0.8617"); (* dgf_base_tfo *)
           d= (of_string "-0.8112"); e=(of_string "0.3054"); f= (of_string "-0.4986");
           g= (of_string "-0.2996"); h= (of_string "-0.9494"); i= (of_string "-0.0940");
           tx=(of_string "6.4273"); ty= (of_string "-5.1944"); tz= (of_string "-3.7807") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "4.1214"); y = (of_string "6.7116"); z = (of_string "-1.9049") }, (* C5'  *)
      { x = (of_string "3.3465"); y = (of_string "5.9610"); z = (of_string "-2.0607") }, (* H5'  *)
      { x = (of_string "4.0789"); y = (of_string "7.2928"); z = (of_string "-0.9837") }, (* H5'' *)
      { x = (of_string "5.4170"); y = (of_string "5.9293"); z = (of_string "-1.8186") }, (* C4'  *)
      { x = (of_string "5.4506"); y = (of_string "5.3400"); z = (of_string "-0.9023") }, (* H4'  *)
      { x = (of_string "5.5067"); y = (of_string "5.0417"); z = (of_string "-2.9703") }, (* O4'  *)
      { x = (of_string "6.8650"); y = (of_string "4.9152"); z = (of_string "-3.3612") }, (* C1'  *)
      { x = (of_string "7.1090"); y = (of_string "3.8577"); z = (of_string "-3.2603") }, (* H1'  *)
      { x = (of_string "7.7152"); y = (of_string "5.7282"); z = (of_string "-2.3894") }, (* C2'  *)
      { x = (of_string "8.5029"); y = (of_string "6.2356"); z = (of_string "-2.9463") }, (* H2'' *)
      { x = (of_string "8.1036"); y = (of_string "4.8568"); z = (of_string "-1.3419") }, (* O2'  *)
      { x = (of_string "8.3270"); y = (of_string "3.9651"); z = (of_string "-1.6184") }, (* H2'  *)
      { x = (of_string "6.7003"); y = (of_string "6.7565"); z = (of_string "-1.8911") }, (* C3'  *)
      { x = (of_string "6.5898"); y = (of_string "7.5329"); z = (of_string "-2.6482") }, (* H3'  *)
      { x = (of_string "7.0505"); y = (of_string "7.2878"); z = (of_string "-0.6105") }, (* O3'  *)
      { x = (of_string "9.6740"); y = (of_string "4.7656"); z = (of_string "-7.6614") }, (* N1   *)
      { x = (of_string "9.0739"); y = (of_string "4.3013"); z = (of_string "-5.3941") }, (* N3   *)
      { x = (of_string "9.8416"); y = (of_string "4.2192"); z = (of_string "-6.4581") }, (* C2   *)
      { x = (of_string "7.9885"); y = (of_string "5.0632"); z = (of_string "-5.6446") }, (* C4   *)
      { x = (of_string "7.6822"); y = (of_string "5.6856"); z = (of_string "-6.8194") }, (* C5   *)
      { x = (of_string "8.5831"); y = (of_string "5.5215"); z = (of_string "-7.8840") }, (* C6 *)
      (A (
      { x = (of_string "8.4084"); y = (of_string "6.0747"); z = (of_string "-9.0933") }, (* N6   *)
      { x = (of_string "6.4857"); y = (of_string "6.3816"); z = (of_string "-6.7035") }, (* N7   *)
      { x = (of_string "6.9740"); y = (of_string "5.3703"); z = (of_string "-4.7760") }, (* N9   *)
      { x = (of_string "6.1133"); y = (of_string "6.1613"); z = (of_string "-5.4808") }, (* C8   *)
      { x = (of_string "10.7627"); y = (of_string "3.6375"); z = (of_string "-6.4220") }, (* H2   *)
      { x = (of_string "7.6031"); y = (of_string "6.6390"); z = (of_string "-9.2733") }, (* H61  *)
      { x = (of_string "9.1004"); y = (of_string "5.9708"); z = (of_string "-9.7893") }, (* H62  *)
      { x = (of_string "5.1705"); y = (of_string "6.6830"); z = (of_string "-5.3167") }) (* H8   *)
      )
    )

let rA04
  = N(
      {    a= (of_string "-0.5426"); b= (of_string "-0.8175"); c=(of_string "0.1929"); (* dgf_base_tfo *)
           d=(of_string "0.8304"); e= (of_string "-0.5567"); f= (of_string "-0.0237");
           g=(of_string "0.1267"); h=(of_string "0.1473"); i=(of_string "0.9809");
           tx= (of_string "-0.5075"); ty=(of_string "8.3929"); tz=(of_string "0.2229") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "5.4352"); y = (of_string "8.2183"); z = (of_string "-2.7757") }, (* C5'  *)
      { x = (of_string "5.3830"); y = (of_string "8.7883"); z = (of_string "-1.8481") }, (* H5'  *)
      { x = (of_string "5.7729"); y = (of_string "8.7436"); z = (of_string "-3.6691") }, (* H5'' *)
      { x = (of_string "6.4830"); y = (of_string "7.1518"); z = (of_string "-2.5252") }, (* C4'  *)
      { x = (of_string "7.4749"); y = (of_string "7.5972"); z = (of_string "-2.4482") }, (* H4'  *)
      { x = (of_string "6.1626"); y = (of_string "6.4620"); z = (of_string "-1.2827") }, (* O4'  *)
      { x = (of_string "6.5431"); y = (of_string "5.0992"); z = (of_string "-1.3905") }, (* C1'  *)
      { x = (of_string "7.2871"); y = (of_string "4.9328"); z = (of_string "-0.6114") }, (* H1'  *)
      { x = (of_string "7.1852"); y = (of_string "4.8935"); z = (of_string "-2.7592") }, (* C2'  *)
      { x = (of_string "6.8573"); y = (of_string "3.9363"); z = (of_string "-3.1645") }, (* H2'' *)
      { x = (of_string "8.5780"); y = (of_string "5.1025"); z = (of_string "-2.6046") }, (* O2'  *)
      { x = (of_string "8.9516"); y = (of_string "4.7577"); z = (of_string "-1.7902") }, (* H2'  *)
      { x = (of_string "6.5522"); y = (of_string "6.0300"); z = (of_string "-3.5612") }, (* C3'  *)
      { x = (of_string "5.5420"); y = (of_string "5.7356"); z = (of_string "-3.8459") }, (* H3'  *)
      { x = (of_string "7.3487"); y = (of_string "6.4089"); z = (of_string "-4.6867") }, (* O3'  *)
      { x = (of_string "3.6343"); y = (of_string "2.6680"); z = (of_string "2.0783") }, (* N1   *)
      { x = (of_string "5.4505"); y = (of_string "3.9805"); z = (of_string "1.2446") }, (* N3   *)
      { x = (of_string "4.7540"); y = (of_string "3.3816"); z = (of_string "2.1851") }, (* C2   *)
      { x = (of_string "4.8805"); y = (of_string "3.7951"); z = (of_string "0.0354") }, (* C4   *)
      { x = (of_string "3.7416"); y = (of_string "3.0925"); z = (of_string "-0.2305") }, (* C5   *)
      { x = (of_string "3.0873"); y = (of_string "2.4980"); z = (of_string "0.8606") }, (* C6 *)
      (A (
      { x = (of_string "1.9600"); y = (of_string "1.7805"); z = (of_string "0.7462") }, (* N6   *)
      { x = (of_string "3.4605"); y = (of_string "3.1184"); z = (of_string "-1.5906") }, (* N7   *)
      { x = (of_string "5.3247"); y = (of_string "4.2695"); z = (of_string "-1.1710") }, (* N9   *)
      { x = (of_string "4.4244"); y = (of_string "3.8244"); z = (of_string "-2.0953") }, (* C8   *)
      { x = (of_string "5.0814"); y = (of_string "3.4352"); z = (of_string "3.2234") }, (* H2   *)
      { x = (of_string "1.5423"); y = (of_string "1.6454"); z = (of_string "-0.1520") }, (* H61  *)
      { x = (of_string "1.5716"); y = (of_string "1.3398"); z = (of_string "1.5392") }, (* H62  *)
      { x = (of_string "4.2675"); y = (of_string "3.8876"); z = (of_string "-3.1721") }) (* H8   *)
      )
    )

let rA05
  = N(
      {    a= (of_string "-0.5891"); b=(of_string "0.0449"); c=(of_string "0.8068"); (* dgf_base_tfo *)
           d=(of_string "0.5375"); e=(of_string "0.7673"); f=(of_string "0.3498");
           g= (of_string "-0.6034"); h=(of_string "0.6397"); i= (of_string "-0.4762");
           tx= (of_string "-0.3019"); ty= (of_string "-3.7679"); tz= (of_string "-9.5913") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "4.5778"); y = (of_string "6.6594"); z = (of_string "-4.0364") }, (* C5'  *)
      { x = (of_string "4.9220"); y = (of_string "7.1963"); z = (of_string "-4.9204") }, (* H5'  *)
      { x = (of_string "3.7996"); y = (of_string "5.9091"); z = (of_string "-4.1764") }, (* H5'' *)
      { x = (of_string "5.7873"); y = (of_string "5.8869"); z = (of_string "-3.5482") }, (* C4'  *)
      { x = (of_string "6.0405"); y = (of_string "5.0875"); z = (of_string "-4.2446") }, (* H4'  *)
      { x = (of_string "6.9135"); y = (of_string "6.8036"); z = (of_string "-3.4310") }, (* O4'  *)
      { x = (of_string "7.7293"); y = (of_string "6.4084"); z = (of_string "-2.3392") }, (* C1'  *)
      { x = (of_string "8.7078"); y = (of_string "6.1815"); z = (of_string "-2.7624") }, (* H1'  *)
      { x = (of_string "7.1305"); y = (of_string "5.1418"); z = (of_string "-1.7347") }, (* C2'  *)
      { x = (of_string "7.2040"); y = (of_string "5.1982"); z = (of_string "-0.6486") }, (* H2'' *)
      { x = (of_string "7.7417"); y = (of_string "4.0392"); z = (of_string "-2.3813") }, (* O2'  *)
      { x = (of_string "8.6785"); y = (of_string "4.1443"); z = (of_string "-2.5630") }, (* H2'  *)
      { x = (of_string "5.6666"); y = (of_string "5.2728"); z = (of_string "-2.1536") }, (* C3'  *)
      { x = (of_string "5.1747"); y = (of_string "5.9805"); z = (of_string "-1.4863") }, (* H3'  *)
      { x = (of_string "4.9997"); y = (of_string "4.0086"); z = (of_string "-2.1973") }, (* O3'  *)
      { x = (of_string "10.2594"); y = (of_string "10.6774"); z = (of_string "-1.0056") }, (* N1   *)
      { x = (of_string "9.7528"); y = (of_string "8.7080"); z = (of_string "-2.2631") }, (* N3   *)
      { x = (of_string "10.4471"); y = (of_string "9.7876"); z = (of_string "-1.9791") }, (* C2   *)
      { x = (of_string "8.7271"); y = (of_string "8.5575"); z = (of_string "-1.3991") }, (* C4   *)
      { x = (of_string "8.4100"); y = (of_string "9.3803"); z = (of_string "-0.3580") }, (* C5   *)
      { x = (of_string "9.2294"); y = (of_string "10.5030"); z = (of_string "-0.1574") }, (* C6 *)
      (A (
      { x = (of_string "9.0349"); y = (of_string "11.3951"); z = (of_string "0.8250") }, (* N6   *)
      { x = (of_string "7.2891"); y = (of_string "8.9068"); z = (of_string "0.3121") }, (* N7   *)
      { x = (of_string "7.7962"); y = (of_string "7.5519"); z = (of_string "-1.3859") }, (* N9   *)
      { x = (of_string "6.9702"); y = (of_string "7.8292"); z = (of_string "-0.3353") }, (* C8   *)
      { x = (of_string "11.3132"); y = (of_string "10.0537"); z = (of_string "-2.5851") }, (* H2   *)
      { x = (of_string "8.2741"); y = (of_string "11.2784"); z = (of_string "1.4629") }, (* H61  *)
      { x = (of_string "9.6733"); y = (of_string "12.1368"); z = (of_string "0.9529") }, (* H62  *)
      { x = (of_string "6.0888"); y = (of_string "7.3990"); z = (of_string "0.1403") }) (* H8   *)
      )
    )

let rA06
  = N(
      {    a= (of_string "-0.9815"); b=(of_string "0.0731"); c= (of_string "-0.1772"); (* dgf_base_tfo *)
           d=(of_string "0.1912"); e=(of_string "0.3054"); f= (of_string "-0.9328");
           g= (of_string "-0.0141"); h= (of_string "-0.9494"); i= (of_string "-0.3137");
           tx=(of_string "5.7506"); ty= (of_string "-5.1944"); tz=(of_string "4.7470") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "4.1214"); y = (of_string "6.7116"); z = (of_string "-1.9049") }, (* C5'  *)
      { x = (of_string "3.3465"); y = (of_string "5.9610"); z = (of_string "-2.0607") }, (* H5'  *)
      { x = (of_string "4.0789"); y = (of_string "7.2928"); z = (of_string "-0.9837") }, (* H5'' *)
      { x = (of_string "5.4170"); y = (of_string "5.9293"); z = (of_string "-1.8186") }, (* C4'  *)
      { x = (of_string "5.4506"); y = (of_string "5.3400"); z = (of_string "-0.9023") }, (* H4'  *)
      { x = (of_string "5.5067"); y = (of_string "5.0417"); z = (of_string "-2.9703") }, (* O4'  *)
      { x = (of_string "6.8650"); y = (of_string "4.9152"); z = (of_string "-3.3612") }, (* C1'  *)
      { x = (of_string "7.1090"); y = (of_string "3.8577"); z = (of_string "-3.2603") }, (* H1'  *)
      { x = (of_string "7.7152"); y = (of_string "5.7282"); z = (of_string "-2.3894") }, (* C2'  *)
      { x = (of_string "8.5029"); y = (of_string "6.2356"); z = (of_string "-2.9463") }, (* H2'' *)
      { x = (of_string "8.1036"); y = (of_string "4.8568"); z = (of_string "-1.3419") }, (* O2'  *)
      { x = (of_string "8.3270"); y = (of_string "3.9651"); z = (of_string "-1.6184") }, (* H2'  *)
      { x = (of_string "6.7003"); y = (of_string "6.7565"); z = (of_string "-1.8911") }, (* C3'  *)
      { x = (of_string "6.5898"); y = (of_string "7.5329"); z = (of_string "-2.6482") }, (* H3'  *)
      { x = (of_string "7.0505"); y = (of_string "7.2878"); z = (of_string "-0.6105") }, (* O3'  *)
      { x = (of_string "6.6624"); y = (of_string "3.5061"); z = (of_string "-8.2986") }, (* N1   *)
      { x = (of_string "6.5810"); y = (of_string "3.2570"); z = (of_string "-5.9221") }, (* N3   *)
      { x = (of_string "6.5151"); y = (of_string "2.8263"); z = (of_string "-7.1625") }, (* C2   *)
      { x = (of_string "6.8364"); y = (of_string "4.5817"); z = (of_string "-5.8882") }, (* C4   *)
      { x = (of_string "7.0116"); y = (of_string "5.4064"); z = (of_string "-6.9609") }, (* C5   *)
      { x = (of_string "6.9173"); y = (of_string "4.8260"); z = (of_string "-8.2361") }, (* C6 *)
      (A (
      { x = (of_string "7.0668"); y = (of_string "5.5163"); z = (of_string "-9.3763") }, (* N6   *)
      { x = (of_string "7.2573"); y = (of_string "6.7070"); z = (of_string "-6.5394") }, (* N7   *)
      { x = (of_string "6.9740"); y = (of_string "5.3703"); z = (of_string "-4.7760") }, (* N9   *)
      { x = (of_string "7.2238"); y = (of_string "6.6275"); z = (of_string "-5.2453") }, (* C8   *)
      { x = (of_string "6.3146"); y = (of_string "1.7741"); z = (of_string "-7.3641") }, (* H2   *)
      { x = (of_string "7.2568"); y = (of_string "6.4972"); z = (of_string "-9.3456") }, (* H61  *)
      { x = (of_string "7.0437"); y = (of_string "5.0478"); z = (of_string "-10.2446") }, (* H62  *)
      { x = (of_string "7.4108"); y = (of_string "7.6227"); z = (of_string "-4.8418") }) (* H8   *)
      )
    )

let rA07
  = N(
      {    a=(of_string "0.2379"); b=(of_string "0.1310"); c= (of_string "-0.9624"); (* dgf_base_tfo *)
           d= (of_string "-0.5876"); e= (of_string "-0.7696"); f= (of_string "-0.2499");
           g= (of_string "-0.7734"); h=(of_string "0.6249"); i= (of_string "-0.1061");
           tx=(of_string "30.9870"); ty= (of_string "-26.9344"); tz=(of_string "42.6416") },
      {    a=(of_string "0.7529"); b=(of_string "0.1548"); c=(of_string "0.6397"); (* P_O3'_275_tfo *)
           d=(of_string "0.2952"); e= (of_string "-0.9481"); f= (of_string "-0.1180");
           g=(of_string "0.5882"); h=(of_string "0.2777"); i= (of_string "-0.7595");
           tx= (of_string "-58.8919"); ty= (of_string "-11.3095"); tz=(of_string "6.0866") },
      {    a= (of_string "-0.0239"); b=(of_string "0.9667"); c= (of_string "-0.2546"); (* P_O3'_180_tfo *)
           d=(of_string "0.9731"); e= (of_string "-0.0359"); f= (of_string "-0.2275");
           g= (of_string "-0.2290"); h= (of_string "-0.2532"); i= (of_string "-0.9399");
           tx=(of_string "3.5401"); ty= (of_string "-29.7913"); tz=(of_string "52.2796") },
      {    a= (of_string "-0.8912"); b= (of_string "-0.4531"); c=(of_string "0.0242"); (* P_O3'_60_tfo *)
           d= (of_string "-0.1183"); e=(of_string "0.1805"); f= (of_string "-0.9764");
           g=(of_string "0.4380"); h= (of_string "-0.8730"); i= (of_string "-0.2145");
           tx=(of_string "19.9023"); ty=(of_string "54.8054"); tz=(of_string "15.2799") },
      { x = (of_string "41.8210"); y = (of_string "8.3880"); z = (of_string "43.5890") }, (* P    *)
      { x = (of_string "42.5400"); y = (of_string "8.0450"); z = (of_string "44.8330") }, (* O1P  *)
      { x = (of_string "42.2470"); y = (of_string "9.6920"); z = (of_string "42.9910") }, (* O2P  *)
      { x = (of_string "40.2550"); y = (of_string "8.2030"); z = (of_string "43.7340") }, (* O5'  *)
      { x = (of_string "39.3505"); y = (of_string "8.4697"); z = (of_string "42.6565") }, (* C5'  *)
      { x = (of_string "39.1377"); y = (of_string "7.5433"); z = (of_string "42.1230") }, (* H5'  *)
      { x = (of_string "39.7203"); y = (of_string "9.3119"); z = (of_string "42.0717") }, (* H5'' *)
      { x = (of_string "38.0405"); y = (of_string "8.9195"); z = (of_string "43.2869") }, (* C4'  *)
      { x = (of_string "37.3687"); y = (of_string "9.3036"); z = (of_string "42.5193") }, (* H4'  *)
      { x = (of_string "37.4319"); y = (of_string "7.8146"); z = (of_string "43.9387") }, (* O4'  *)
      { x = (of_string "37.1959"); y = (of_string "8.1354"); z = (of_string "45.3237") }, (* C1'  *)
      { x = (of_string "36.1788"); y = (of_string "8.5202"); z = (of_string "45.3970") }, (* H1'  *)
      { x = (of_string "38.1721"); y = (of_string "9.2328"); z = (of_string "45.6504") }, (* C2'  *)
      { x = (of_string "39.1555"); y = (of_string "8.7939"); z = (of_string "45.8188") }, (* H2'' *)
      { x = (of_string "37.7862"); y = (of_string "10.0617"); z = (of_string "46.7013") }, (* O2'  *)
      { x = (of_string "37.3087"); y = (of_string "9.6229"); z = (of_string "47.4092") }, (* H2'  *)
      { x = (of_string "38.1844"); y = (of_string "10.0268"); z = (of_string "44.3367") }, (* C3'  *)
      { x = (of_string "39.1578"); y = (of_string "10.5054"); z = (of_string "44.2289") }, (* H3'  *)
      { x = (of_string "37.0547"); y = (of_string "10.9127"); z = (of_string "44.3441") }, (* O3'  *)
      { x = (of_string "34.8811"); y = (of_string "4.2072"); z = (of_string "47.5784") }, (* N1   *)
      { x = (of_string "35.1084"); y = (of_string "6.1336"); z = (of_string "46.1818") }, (* N3   *)
      { x = (of_string "34.4108"); y = (of_string "5.1360"); z = (of_string "46.7207") }, (* C2   *)
      { x = (of_string "36.3908"); y = (of_string "6.1224"); z = (of_string "46.6053") }, (* C4   *)
      { x = (of_string "36.9819"); y = (of_string "5.2334"); z = (of_string "47.4697") }, (* C5   *)
      { x = (of_string "36.1786"); y = (of_string "4.1985"); z = (of_string "48.0035") }, (* C6 *)
      (A (
      { x = (of_string "36.6103"); y = (of_string "3.2749"); z = (of_string "48.8452") }, (* N6   *)
      { x = (of_string "38.3236"); y = (of_string "5.5522"); z = (of_string "47.6595") }, (* N7   *)
      { x = (of_string "37.3887"); y = (of_string "7.0024"); z = (of_string "46.2437") }, (* N9   *)
      { x = (of_string "38.5055"); y = (of_string "6.6096"); z = (of_string "46.9057") }, (* C8   *)
      { x = (of_string "33.3553"); y = (of_string "5.0152"); z = (of_string "46.4771") }, (* H2   *)
      { x = (of_string "37.5730"); y = (of_string "3.2804"); z = (of_string "49.1507") }, (* H61  *)
      { x = (of_string "35.9775"); y = (of_string "2.5638"); z = (of_string "49.1828") }, (* H62  *)
      { x = (of_string "39.5461"); y = (of_string "6.9184"); z = (of_string "47.0041") }) (* H8   *)
      )
    )

let rA08
  = N(
      {    a=(of_string "0.1084"); b= (of_string "-0.0895"); c= (of_string "-0.9901"); (* dgf_base_tfo *)
           d=(of_string "0.9789"); e= (of_string "-0.1638"); f=(of_string "0.1220");
           g= (of_string "-0.1731"); h= (of_string "-0.9824"); i=(of_string "0.0698");
           tx= (of_string "-2.9039"); ty=(of_string "47.2655"); tz=(of_string "33.0094") },
      {    a=(of_string "0.7529"); b=(of_string "0.1548"); c=(of_string "0.6397"); (* P_O3'_275_tfo *)
           d=(of_string "0.2952"); e= (of_string "-0.9481"); f= (of_string "-0.1180");
           g=(of_string "0.5882"); h=(of_string "0.2777"); i= (of_string "-0.7595");
           tx= (of_string "-58.8919"); ty= (of_string "-11.3095"); tz=(of_string "6.0866") },
      {    a= (of_string "-0.0239"); b=(of_string "0.9667"); c= (of_string "-0.2546"); (* P_O3'_180_tfo *)
           d=(of_string "0.9731"); e= (of_string "-0.0359"); f= (of_string "-0.2275");
           g= (of_string "-0.2290"); h= (of_string "-0.2532"); i= (of_string "-0.9399");
           tx=(of_string "3.5401"); ty= (of_string "-29.7913"); tz=(of_string "52.2796") },
      {    a= (of_string "-0.8912"); b= (of_string "-0.4531"); c=(of_string "0.0242"); (* P_O3'_60_tfo *)
           d= (of_string "-0.1183"); e=(of_string "0.1805"); f= (of_string "-0.9764");
           g=(of_string "0.4380"); h= (of_string "-0.8730"); i= (of_string "-0.2145");
           tx=(of_string "19.9023"); ty=(of_string "54.8054"); tz=(of_string "15.2799") },
      { x = (of_string "41.8210"); y = (of_string "8.3880"); z = (of_string "43.5890") }, (* P    *)
      { x = (of_string "42.5400"); y = (of_string "8.0450"); z = (of_string "44.8330") }, (* O1P  *)
      { x = (of_string "42.2470"); y = (of_string "9.6920"); z = (of_string "42.9910") }, (* O2P  *)
      { x = (of_string "40.2550"); y = (of_string "8.2030"); z = (of_string "43.7340") }, (* O5'  *)
      { x = (of_string "39.4850"); y = (of_string "8.9301"); z = (of_string "44.6977") }, (* C5'  *)
      { x = (of_string "39.0638"); y = (of_string "9.8199"); z = (of_string "44.2296") }, (* H5'  *)
      { x = (of_string "40.0757"); y = (of_string "9.0713"); z = (of_string "45.6029") }, (* H5'' *)
      { x = (of_string "38.3102"); y = (of_string "8.0414"); z = (of_string "45.0789") }, (* C4'  *)
      { x = (of_string "37.7842"); y = (of_string "8.4637"); z = (of_string "45.9351") }, (* H4'  *)
      { x = (of_string "37.4200"); y = (of_string "7.9453"); z = (of_string "43.9769") }, (* O4'  *)
      { x = (of_string "37.2249"); y = (of_string "6.5609"); z = (of_string "43.6273") }, (* C1'  *)
      { x = (of_string "36.3360"); y = (of_string "6.2168"); z = (of_string "44.1561") }, (* H1'  *)
      { x = (of_string "38.4347"); y = (of_string "5.8414"); z = (of_string "44.1590") }, (* C2'  *)
      { x = (of_string "39.2688"); y = (of_string "5.9974"); z = (of_string "43.4749") }, (* H2'' *)
      { x = (of_string "38.2344"); y = (of_string "4.4907"); z = (of_string "44.4348") }, (* O2'  *)
      { x = (of_string "37.6374"); y = (of_string "4.0386"); z = (of_string "43.8341") }, (* H2'  *)
      { x = (of_string "38.6926"); y = (of_string "6.6079"); z = (of_string "45.4637") }, (* C3'  *)
      { x = (of_string "39.7585"); y = (of_string "6.5640"); z = (of_string "45.6877") }, (* H3'  *)
      { x = (of_string "37.8238"); y = (of_string "6.0705"); z = (of_string "46.4723") }, (* O3'  *)
      { x = (of_string "33.9162"); y = (of_string "6.2598"); z = (of_string "39.7758") }, (* N1   *)
      { x = (of_string "34.6709"); y = (of_string "6.5759"); z = (of_string "42.0215") }, (* N3   *)
      { x = (of_string "33.7257"); y = (of_string "6.5186"); z = (of_string "41.0858") }, (* C2   *)
      { x = (of_string "35.8935"); y = (of_string "6.3324"); z = (of_string "41.5018") }, (* C4   *)
      { x = (of_string "36.2105"); y = (of_string "6.0601"); z = (of_string "40.1932") }, (* C5   *)
      { x = (of_string "35.1538"); y = (of_string "6.0151"); z = (of_string "39.2537") }, (* C6 *)
      (A (
      { x = (of_string "35.3088"); y = (of_string "5.7642"); z = (of_string "37.9649") }, (* N6   *)
      { x = (of_string "37.5818"); y = (of_string "5.8677"); z = (of_string "40.0507") }, (* N7   *)
      { x = (of_string "37.0932"); y = (of_string "6.3197"); z = (of_string "42.1810") }, (* N9   *)
      { x = (of_string "38.0509"); y = (of_string "6.0354"); z = (of_string "41.2635") }, (* C8   *)
      { x = (of_string "32.6830"); y = (of_string "6.6898"); z = (of_string "41.3532") }, (* H2   *)
      { x = (of_string "36.2305"); y = (of_string "5.5855"); z = (of_string "37.5925") }, (* H61  *)
      { x = (of_string "34.5056"); y = (of_string "5.7512"); z = (of_string "37.3528") }, (* H62  *)
      { x = (of_string "39.1318"); y = (of_string "5.8993"); z = (of_string "41.2285") }) (* H8   *)
      )
    )

let rA09
  = N(
      {    a=(of_string "0.8467"); b=(of_string "0.4166"); c= (of_string "-0.3311"); (* dgf_base_tfo *)
           d= (of_string "-0.3962"); e=(of_string "0.9089"); f=(of_string "0.1303");
           g=(of_string "0.3552"); h=(of_string "0.0209"); i=(of_string "0.9346");
           tx= (of_string "-42.7319"); ty= (of_string "-26.6223"); tz= (of_string "-29.8163") },
      {    a=(of_string "0.7529"); b=(of_string "0.1548"); c=(of_string "0.6397"); (* P_O3'_275_tfo *)
           d=(of_string "0.2952"); e= (of_string "-0.9481"); f= (of_string "-0.1180");
           g=(of_string "0.5882"); h=(of_string "0.2777"); i= (of_string "-0.7595");
           tx= (of_string "-58.8919"); ty= (of_string "-11.3095"); tz=(of_string "6.0866") },
      {    a= (of_string "-0.0239"); b=(of_string "0.9667"); c= (of_string "-0.2546"); (* P_O3'_180_tfo *)
           d=(of_string "0.9731"); e= (of_string "-0.0359"); f= (of_string "-0.2275");
           g= (of_string "-0.2290"); h= (of_string "-0.2532"); i= (of_string "-0.9399");
           tx=(of_string "3.5401"); ty= (of_string "-29.7913"); tz=(of_string "52.2796") },
      {    a= (of_string "-0.8912"); b= (of_string "-0.4531"); c=(of_string "0.0242"); (* P_O3'_60_tfo *)
           d= (of_string "-0.1183"); e=(of_string "0.1805"); f= (of_string "-0.9764");
           g=(of_string "0.4380"); h= (of_string "-0.8730"); i= (of_string "-0.2145");
           tx=(of_string "19.9023"); ty=(of_string "54.8054"); tz=(of_string "15.2799") },
      { x = (of_string "41.8210"); y = (of_string "8.3880"); z = (of_string "43.5890") }, (* P    *)
      { x = (of_string "42.5400"); y = (of_string "8.0450"); z = (of_string "44.8330") }, (* O1P  *)
      { x = (of_string "42.2470"); y = (of_string "9.6920"); z = (of_string "42.9910") }, (* O2P  *)
      { x = (of_string "40.2550"); y = (of_string "8.2030"); z = (of_string "43.7340") }, (* O5'  *)
      { x = (of_string "39.3505"); y = (of_string "8.4697"); z = (of_string "42.6565") }, (* C5'  *)
      { x = (of_string "39.1377"); y = (of_string "7.5433"); z = (of_string "42.1230") }, (* H5'  *)
      { x = (of_string "39.7203"); y = (of_string "9.3119"); z = (of_string "42.0717") }, (* H5'' *)
      { x = (of_string "38.0405"); y = (of_string "8.9195"); z = (of_string "43.2869") }, (* C4'  *)
      { x = (of_string "37.6479"); y = (of_string "8.1347"); z = (of_string "43.9335") }, (* H4'  *)
      { x = (of_string "38.2691"); y = (of_string "10.0933"); z = (of_string "44.0524") }, (* O4'  *)
      { x = (of_string "37.3999"); y = (of_string "11.1488"); z = (of_string "43.5973") }, (* C1'  *)
      { x = (of_string "36.5061"); y = (of_string "11.1221"); z = (of_string "44.2206") }, (* H1'  *)
      { x = (of_string "37.0364"); y = (of_string "10.7838"); z = (of_string "42.1836") }, (* C2'  *)
      { x = (of_string "37.8636"); y = (of_string "11.0489"); z = (of_string "41.5252") }, (* H2'' *)
      { x = (of_string "35.8275"); y = (of_string "11.3133"); z = (of_string "41.7379") }, (* O2'  *)
      { x = (of_string "35.6214"); y = (of_string "12.1896"); z = (of_string "42.0714") }, (* H2'  *)
      { x = (of_string "36.9316"); y = (of_string "9.2556"); z = (of_string "42.2837") }, (* C3'  *)
      { x = (of_string "37.1778"); y = (of_string "8.8260"); z = (of_string "41.3127") }, (* H3'  *)
      { x = (of_string "35.6285"); y = (of_string "8.9334"); z = (of_string "42.7926") }, (* O3'  *)
      { x = (of_string "38.1482"); y = (of_string "15.2833"); z = (of_string "46.4641") }, (* N1   *)
      { x = (of_string "37.3641"); y = (of_string "13.0968"); z = (of_string "45.9007") }, (* N3   *)
      { x = (of_string "37.5032"); y = (of_string "14.1288"); z = (of_string "46.7300") }, (* C2   *)
      { x = (of_string "37.9570"); y = (of_string "13.3377"); z = (of_string "44.7113") }, (* C4   *)
      { x = (of_string "38.6397"); y = (of_string "14.4660"); z = (of_string "44.3267") }, (* C5   *)
      { x = (of_string "38.7473"); y = (of_string "15.5229"); z = (of_string "45.2609") }, (* C6 *)
      (A (
      { x = (of_string "39.3720"); y = (of_string "16.6649"); z = (of_string "45.0297") }, (* N6   *)
      { x = (of_string "39.1079"); y = (of_string "14.3351"); z = (of_string "43.0223") }, (* N7   *)
      { x = (of_string "38.0132"); y = (of_string "12.4868"); z = (of_string "43.6280") }, (* N9   *)
      { x = (of_string "38.7058"); y = (of_string "13.1402"); z = (of_string "42.6620") }, (* C8   *)
      { x = (of_string "37.0731"); y = (of_string "14.0857"); z = (of_string "47.7306") }, (* H2   *)
      { x = (of_string "39.8113"); y = (of_string "16.8281"); z = (of_string "44.1350") }, (* H61  *)
      { x = (of_string "39.4100"); y = (of_string "17.3741"); z = (of_string "45.7478") }, (* H62  *)
      { x = (of_string "39.0412"); y = (of_string "12.9660"); z = (of_string "41.6397") }) (* H8   *)
      )
    )

let rA10
  = N(
      {    a=(of_string "0.7063"); b=(of_string "0.6317"); c= (of_string "-0.3196"); (* dgf_base_tfo *)
           d= (of_string "-0.0403"); e= (of_string "-0.4149"); f= (of_string "-0.9090");
           g= (of_string "-0.7068"); h=(of_string "0.6549"); i= (of_string "-0.2676");
           tx=(of_string "6.4402"); ty= (of_string "-52.1496"); tz=(of_string "30.8246") },
      {    a=(of_string "0.7529"); b=(of_string "0.1548"); c=(of_string "0.6397"); (* P_O3'_275_tfo *)
           d=(of_string "0.2952"); e= (of_string "-0.9481"); f= (of_string "-0.1180");
           g=(of_string "0.5882"); h=(of_string "0.2777"); i= (of_string "-0.7595");
           tx= (of_string "-58.8919"); ty= (of_string "-11.3095"); tz=(of_string "6.0866") },
      {    a= (of_string "-0.0239"); b=(of_string "0.9667"); c= (of_string "-0.2546"); (* P_O3'_180_tfo *)
           d=(of_string "0.9731"); e= (of_string "-0.0359"); f= (of_string "-0.2275");
           g= (of_string "-0.2290"); h= (of_string "-0.2532"); i= (of_string "-0.9399");
           tx=(of_string "3.5401"); ty= (of_string "-29.7913"); tz=(of_string "52.2796") },
      {    a= (of_string "-0.8912"); b= (of_string "-0.4531"); c=(of_string "0.0242"); (* P_O3'_60_tfo *)
           d= (of_string "-0.1183"); e=(of_string "0.1805"); f= (of_string "-0.9764");
           g=(of_string "0.4380"); h= (of_string "-0.8730"); i= (of_string "-0.2145");
           tx=(of_string "19.9023"); ty=(of_string "54.8054"); tz=(of_string "15.2799") },
      { x = (of_string "41.8210"); y = (of_string "8.3880"); z = (of_string "43.5890") }, (* P    *)
      { x = (of_string "42.5400"); y = (of_string "8.0450"); z = (of_string "44.8330") }, (* O1P  *)
      { x = (of_string "42.2470"); y = (of_string "9.6920"); z = (of_string "42.9910") }, (* O2P  *)
      { x = (of_string "40.2550"); y = (of_string "8.2030"); z = (of_string "43.7340") }, (* O5'  *)
      { x = (of_string "39.4850"); y = (of_string "8.9301"); z = (of_string "44.6977") }, (* C5'  *)
      { x = (of_string "39.0638"); y = (of_string "9.8199"); z = (of_string "44.2296") }, (* H5'  *)
      { x = (of_string "40.0757"); y = (of_string "9.0713"); z = (of_string "45.6029") }, (* H5'' *)
      { x = (of_string "38.3102"); y = (of_string "8.0414"); z = (of_string "45.0789") }, (* C4'  *)
      { x = (of_string "37.7099"); y = (of_string "7.8166"); z = (of_string "44.1973") }, (* H4'  *)
      { x = (of_string "38.8012"); y = (of_string "6.8321"); z = (of_string "45.6380") }, (* O4'  *)
      { x = (of_string "38.2431"); y = (of_string "6.6413"); z = (of_string "46.9529") }, (* C1'  *)
      { x = (of_string "37.3505"); y = (of_string "6.0262"); z = (of_string "46.8385") }, (* H1'  *)
      { x = (of_string "37.8484"); y = (of_string "8.0156"); z = (of_string "47.4214") }, (* C2'  *)
      { x = (of_string "38.7381"); y = (of_string "8.5406"); z = (of_string "47.7690") }, (* H2'' *)
      { x = (of_string "36.8286"); y = (of_string "8.0368"); z = (of_string "48.3701") }, (* O2'  *)
      { x = (of_string "36.8392"); y = (of_string "7.3063"); z = (of_string "48.9929") }, (* H2'  *)
      { x = (of_string "37.3576"); y = (of_string "8.6512"); z = (of_string "46.1132") }, (* C3'  *)
      { x = (of_string "37.5207"); y = (of_string "9.7275"); z = (of_string "46.1671") }, (* H3'  *)
      { x = (of_string "35.9985"); y = (of_string "8.2392"); z = (of_string "45.9032") }, (* O3'  *)
      { x = (of_string "39.9117"); y = (of_string "2.2278"); z = (of_string "48.8527") }, (* N1   *)
      { x = (of_string "38.6207"); y = (of_string "3.6941"); z = (of_string "47.4757") }, (* N3   *)
      { x = (of_string "38.9872"); y = (of_string "2.4888"); z = (of_string "47.9057") }, (* C2   *)
      { x = (of_string "39.2961"); y = (of_string "4.6720"); z = (of_string "48.1174") }, (* C4   *)
      { x = (of_string "40.2546"); y = (of_string "4.5307"); z = (of_string "49.0912") }, (* C5   *)
      { x = (of_string "40.5932"); y = (of_string "3.2189"); z = (of_string "49.4985") }, (* C6 *)
      (A (
      { x = (of_string "41.4938"); y = (of_string "2.9317"); z = (of_string "50.4229") }, (* N6   *)
      { x = (of_string "40.7195"); y = (of_string "5.7755"); z = (of_string "49.5060") }, (* N7   *)
      { x = (of_string "39.1730"); y = (of_string "6.0305"); z = (of_string "47.9170") }, (* N9   *)
      { x = (of_string "40.0413"); y = (of_string "6.6250"); z = (of_string "48.7728") }, (* C8   *)
      { x = (of_string "38.5257"); y = (of_string "1.5960"); z = (of_string "47.4838") }, (* H2   *)
      { x = (of_string "41.9907"); y = (of_string "3.6753"); z = (of_string "50.8921") }, (* H61  *)
      { x = (of_string "41.6848"); y = (of_string "1.9687"); z = (of_string "50.6599") }, (* H62  *)
      { x = (of_string "40.3571"); y = (of_string "7.6321"); z = (of_string "49.0452") }) (* H8   *)
      )
    )

let rAs = [rA01;rA02;rA03;rA04;rA05;rA06;rA07;rA08;rA09;rA10]

let rC
  = N(
      {    a= (of_string "-0.0359"); b= (of_string "-0.8071"); c=(of_string "0.5894"); (* dgf_base_tfo *)
           d= (of_string "-0.2669"); e=(of_string "0.5761"); f=(of_string "0.7726");
           g= (of_string "-0.9631"); h= (of_string "-0.1296"); i= (of_string "-0.2361");
           tx=(of_string "0.1584"); ty=(of_string "8.3434"); tz=(of_string "0.5434") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "5.2430"); y = (of_string "-8.2420"); z = (of_string "2.8260") }, (* C5'  *)
      { x = (of_string "5.1974"); y = (of_string "-8.8497"); z = (of_string "1.9223") }, (* H5'  *)
      { x = (of_string "5.5548"); y = (of_string "-8.7348"); z = (of_string "3.7469") }, (* H5'' *)
      { x = (of_string "6.3140"); y = (of_string "-7.2060"); z = (of_string "2.5510") }, (* C4'  *)
      { x = (of_string "7.2954"); y = (of_string "-7.6762"); z = (of_string "2.4898") }, (* H4'  *)
      { x = (of_string "6.0140"); y = (of_string "-6.5420"); z = (of_string "1.2890") }, (* O4'  *)
      { x = (of_string "6.4190"); y = (of_string "-5.1840"); z = (of_string "1.3620") }, (* C1'  *)
      { x = (of_string "7.1608"); y = (of_string "-5.0495"); z = (of_string "0.5747") }, (* H1'  *)
      { x = (of_string "7.0760"); y = (of_string "-4.9560"); z = (of_string "2.7270") }, (* C2'  *)
      { x = (of_string "6.7770"); y = (of_string "-3.9803"); z = (of_string "3.1099") }, (* H2'' *)
      { x = (of_string "8.4500"); y = (of_string "-5.1930"); z = (of_string "2.5810") }, (* O2'  *)
      { x = (of_string "8.8309"); y = (of_string "-4.8755"); z = (of_string "1.7590") }, (* H2'  *)
      { x = (of_string "6.4060"); y = (of_string "-6.0590"); z = (of_string "3.5580") }, (* C3'  *)
      { x = (of_string "5.4021"); y = (of_string "-5.7313"); z = (of_string "3.8281") }, (* H3'  *)
      { x = (of_string "7.1570"); y = (of_string "-6.4240"); z = (of_string "4.7070") }, (* O3'  *)
      { x = (of_string "5.2170"); y = (of_string "-4.3260"); z = (of_string "1.1690") }, (* N1   *)
      { x = (of_string "4.2960"); y = (of_string "-2.2560"); z = (of_string "0.6290") }, (* N3   *)
      { x = (of_string "5.4330"); y = (of_string "-3.0200"); z = (of_string "0.7990") }, (* C2   *)
      { x = (of_string "2.9930"); y = (of_string "-2.6780"); z = (of_string "0.7940") }, (* C4   *)
      { x = (of_string "2.8670"); y = (of_string "-4.0630"); z = (of_string "1.1830") }, (* C5   *)
      { x = (of_string "3.9570"); y = (of_string "-4.8300"); z = (of_string "1.3550") }, (* C6 *)
      (C (
      { x = (of_string "2.0187"); y = (of_string "-1.8047"); z = (of_string "0.5874") }, (* N4   *)
      { x = (of_string "6.5470"); y = (of_string "-2.5560"); z = (of_string "0.6290") }, (* O2   *)
      { x = (of_string "1.0684"); y = (of_string "-2.1236"); z = (of_string "0.7109") }, (* H41  *)
      { x = (of_string "2.2344"); y = (of_string "-0.8560"); z = (of_string "0.3162") }, (* H42  *)
      { x = (of_string "1.8797"); y = (of_string "-4.4972"); z = (of_string "1.3404") }, (* H5   *)
      { x = (of_string "3.8479"); y = (of_string "-5.8742"); z = (of_string "1.6480") }) (* H6   *)
      )
    )

let rC01
  = N(
      {    a= (of_string "-0.0137"); b= (of_string "-0.8012"); c=(of_string "0.5983"); (* dgf_base_tfo *)
           d= (of_string "-0.2523"); e=(of_string "0.5817"); f=(of_string "0.7733");
           g= (of_string "-0.9675"); h= (of_string "-0.1404"); i= (of_string "-0.2101");
           tx=(of_string "0.2031"); ty=(of_string "8.3874"); tz=(of_string "0.4228") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "5.2416"); y = (of_string "-8.2422"); z = (of_string "2.8181") }, (* C5'  *)
      { x = (of_string "5.2050"); y = (of_string "-8.8128"); z = (of_string "1.8901") }, (* H5'  *)
      { x = (of_string "5.5368"); y = (of_string "-8.7738"); z = (of_string "3.7227") }, (* H5'' *)
      { x = (of_string "6.3232"); y = (of_string "-7.2037"); z = (of_string "2.6002") }, (* C4'  *)
      { x = (of_string "7.3048"); y = (of_string "-7.6757"); z = (of_string "2.5577") }, (* H4'  *)
      { x = (of_string "6.0635"); y = (of_string "-6.5092"); z = (of_string "1.3456") }, (* O4'  *)
      { x = (of_string "6.4697"); y = (of_string "-5.1547"); z = (of_string "1.4629") }, (* C1'  *)
      { x = (of_string "7.2354"); y = (of_string "-5.0043"); z = (of_string "0.7018") }, (* H1'  *)
      { x = (of_string "7.0856"); y = (of_string "-4.9610"); z = (of_string "2.8521") }, (* C2'  *)
      { x = (of_string "6.7777"); y = (of_string "-3.9935"); z = (of_string "3.2487") }, (* H2'' *)
      { x = (of_string "8.4627"); y = (of_string "-5.1992"); z = (of_string "2.7423") }, (* O2'  *)
      { x = (of_string "8.8693"); y = (of_string "-4.8638"); z = (of_string "1.9399") }, (* H2'  *)
      { x = (of_string "6.3877"); y = (of_string "-6.0809"); z = (of_string "3.6362") }, (* C3'  *)
      { x = (of_string "5.3770"); y = (of_string "-5.7562"); z = (of_string "3.8834") }, (* H3'  *)
      { x = (of_string "7.1024"); y = (of_string "-6.4754"); z = (of_string "4.7985") }, (* O3'  *)
      { x = (of_string "5.2764"); y = (of_string "-4.2883"); z = (of_string "1.2538") }, (* N1   *)
      { x = (of_string "4.3777"); y = (of_string "-2.2062"); z = (of_string "0.7229") }, (* N3   *)
      { x = (of_string "5.5069"); y = (of_string "-2.9779"); z = (of_string "0.9088") }, (* C2   *)
      { x = (of_string "3.0693"); y = (of_string "-2.6246"); z = (of_string "0.8500") }, (* C4   *)
      { x = (of_string "2.9279"); y = (of_string "-4.0146"); z = (of_string "1.2149") }, (* C5   *)
      { x = (of_string "4.0101"); y = (of_string "-4.7892"); z = (of_string "1.4017") }, (* C6 *)
      (C (
      { x = (of_string "2.1040"); y = (of_string "-1.7437"); z = (of_string "0.6331") }, (* N4   *)
      { x = (of_string "6.6267"); y = (of_string "-2.5166"); z = (of_string "0.7728") }, (* O2   *)
      { x = (of_string "1.1496"); y = (of_string "-2.0600"); z = (of_string "0.7287") }, (* H41  *)
      { x = (of_string "2.3303"); y = (of_string "-0.7921"); z = (of_string "0.3815") }, (* H42  *)
      { x = (of_string "1.9353"); y = (of_string "-4.4465"); z = (of_string "1.3419") }, (* H5   *)
      { x = (of_string "3.8895"); y = (of_string "-5.8371"); z = (of_string "1.6762") }) (* H6   *)
      )
    )

let rC02
  = N(
      {    a=(of_string "0.5141"); b=(of_string "0.0246"); c=(of_string "0.8574"); (* dgf_base_tfo *)
           d= (of_string "-0.5547"); e= (of_string "-0.7529"); f=(of_string "0.3542");
           g=(of_string "0.6542"); h= (of_string "-0.6577"); i= (of_string "-0.3734");
           tx= (of_string "-9.1111"); ty= (of_string "-3.4598"); tz= (of_string "-3.2939") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "4.3825"); y = (of_string "-6.6585"); z = (of_string "4.0489") }, (* C5'  *)
      { x = (of_string "4.6841"); y = (of_string "-7.2019"); z = (of_string "4.9443") }, (* H5'  *)
      { x = (of_string "3.6189"); y = (of_string "-5.8889"); z = (of_string "4.1625") }, (* H5'' *)
      { x = (of_string "5.6255"); y = (of_string "-5.9175"); z = (of_string "3.5998") }, (* C4'  *)
      { x = (of_string "5.8732"); y = (of_string "-5.1228"); z = (of_string "4.3034") }, (* H4'  *)
      { x = (of_string "6.7337"); y = (of_string "-6.8605"); z = (of_string "3.5222") }, (* O4'  *)
      { x = (of_string "7.5932"); y = (of_string "-6.4923"); z = (of_string "2.4548") }, (* C1'  *)
      { x = (of_string "8.5661"); y = (of_string "-6.2983"); z = (of_string "2.9064") }, (* H1'  *)
      { x = (of_string "7.0527"); y = (of_string "-5.2012"); z = (of_string "1.8322") }, (* C2'  *)
      { x = (of_string "7.1627"); y = (of_string "-5.2525"); z = (of_string "0.7490") }, (* H2'' *)
      { x = (of_string "7.6666"); y = (of_string "-4.1249"); z = (of_string "2.4880") }, (* O2'  *)
      { x = (of_string "8.5944"); y = (of_string "-4.2543"); z = (of_string "2.6981") }, (* H2'  *)
      { x = (of_string "5.5661"); y = (of_string "-5.3029"); z = (of_string "2.2009") }, (* C3'  *)
      { x = (of_string "5.0841"); y = (of_string "-6.0018"); z = (of_string "1.5172") }, (* H3'  *)
      { x = (of_string "4.9062"); y = (of_string "-4.0452"); z = (of_string "2.2042") }, (* O3'  *)
      { x = (of_string "7.6298"); y = (of_string "-7.6136"); z = (of_string "1.4752") }, (* N1   *)
      { x = (of_string "8.6945"); y = (of_string "-8.7046"); z = (of_string "-0.2857") }, (* N3   *)
      { x = (of_string "8.6943"); y = (of_string "-7.6514"); z = (of_string "0.6066") }, (* C2   *)
      { x = (of_string "7.7426"); y = (of_string "-9.6987"); z = (of_string "-0.3801") }, (* C4   *)
      { x = (of_string "6.6642"); y = (of_string "-9.5742"); z = (of_string "0.5722") }, (* C5   *)
      { x = (of_string "6.6391"); y = (of_string "-8.5592"); z = (of_string "1.4526") }, (* C6 *)
      (C (
      { x = (of_string "7.9033"); y = (of_string "-10.6371"); z = (of_string "-1.3010") }, (* N4   *)
      { x = (of_string "9.5840"); y = (of_string "-6.8186"); z = (of_string "0.6136") }, (* O2   *)
      { x = (of_string "7.2009"); y = (of_string "-11.3604"); z = (of_string "-1.3619") }, (* H41  *)
      { x = (of_string "8.7058"); y = (of_string "-10.6168"); z = (of_string "-1.9140") }, (* H42  *)
      { x = (of_string "5.8585"); y = (of_string "-10.3083"); z = (of_string "0.5822") }, (* H5   *)
      { x = (of_string "5.8197"); y = (of_string "-8.4773"); z = (of_string "2.1667") }) (* H6   *)
      )
    )

let rC03
  = N(
      {    a= (of_string "-0.4993"); b=(of_string "0.0476"); c=(of_string "0.8651"); (* dgf_base_tfo *)
           d=(of_string "0.8078"); e= (of_string "-0.3353"); f=(of_string "0.4847");
           g=(of_string "0.3132"); h=(of_string "0.9409"); i=(of_string "0.1290");
           tx=(of_string "6.2989"); ty= (of_string "-5.2303"); tz= (of_string "-3.8577") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "3.9938"); y = (of_string "-6.7042"); z = (of_string "1.9023") }, (* C5'  *)
      { x = (of_string "3.2332"); y = (of_string "-5.9343"); z = (of_string "2.0319") }, (* H5'  *)
      { x = (of_string "3.9666"); y = (of_string "-7.2863"); z = (of_string "0.9812") }, (* H5'' *)
      { x = (of_string "5.3098"); y = (of_string "-5.9546"); z = (of_string "1.8564") }, (* C4'  *)
      { x = (of_string "5.3863"); y = (of_string "-5.3702"); z = (of_string "0.9395") }, (* H4'  *)
      { x = (of_string "5.3851"); y = (of_string "-5.0642"); z = (of_string "3.0076") }, (* O4'  *)
      { x = (of_string "6.7315"); y = (of_string "-4.9724"); z = (of_string "3.4462") }, (* C1'  *)
      { x = (of_string "7.0033"); y = (of_string "-3.9202"); z = (of_string "3.3619") }, (* H1'  *)
      { x = (of_string "7.5997"); y = (of_string "-5.8018"); z = (of_string "2.4948") }, (* C2'  *)
      { x = (of_string "8.3627"); y = (of_string "-6.3254"); z = (of_string "3.0707") }, (* H2'' *)
      { x = (of_string "8.0410"); y = (of_string "-4.9501"); z = (of_string "1.4724") }, (* O2'  *)
      { x = (of_string "8.2781"); y = (of_string "-4.0644"); z = (of_string "1.7570") }, (* H2'  *)
      { x = (of_string "6.5701"); y = (of_string "-6.8129"); z = (of_string "1.9714") }, (* C3'  *)
      { x = (of_string "6.4186"); y = (of_string "-7.5809"); z = (of_string "2.7299") }, (* H3'  *)
      { x = (of_string "6.9357"); y = (of_string "-7.3841"); z = (of_string "0.7235") }, (* O3'  *)
      { x = (of_string "6.8024"); y = (of_string "-5.4718"); z = (of_string "4.8475") }, (* N1   *)
      { x = (of_string "7.9218"); y = (of_string "-5.5700"); z = (of_string "6.8877") }, (* N3   *)
      { x = (of_string "7.8908"); y = (of_string "-5.0886"); z = (of_string "5.5944") }, (* C2   *)
      { x = (of_string "6.9789"); y = (of_string "-6.3827"); z = (of_string "7.4823") }, (* C4   *)
      { x = (of_string "5.8742"); y = (of_string "-6.7319"); z = (of_string "6.6202") }, (* C5   *)
      { x = (of_string "5.8182"); y = (of_string "-6.2769"); z = (of_string "5.3570") }, (* C6 *)
      (C (
      { x = (of_string "7.1702"); y = (of_string "-6.7511"); z = (of_string "8.7402") }, (* N4   *)
      { x = (of_string "8.7747"); y = (of_string "-4.3728"); z = (of_string "5.1568") }, (* O2   *)
      { x = (of_string "6.4741"); y = (of_string "-7.3461"); z = (of_string "9.1662") }, (* H41  *)
      { x = (of_string "7.9889"); y = (of_string "-6.4396"); z = (of_string "9.2429") }, (* H42  *)
      { x = (of_string "5.0736"); y = (of_string "-7.3713"); z = (of_string "6.9922") }, (* H5   *)
      { x = (of_string "4.9784"); y = (of_string "-6.5473"); z = (of_string "4.7170") }) (* H6   *)
      )
    )

let rC04
  = N(
      {    a= (of_string "-0.5669"); b= (of_string "-0.8012"); c=(of_string "0.1918"); (* dgf_base_tfo *)
           d= (of_string "-0.8129"); e=(of_string "0.5817"); f=(of_string "0.0273");
           g= (of_string "-0.1334"); h= (of_string "-0.1404"); i= (of_string "-0.9811");
           tx= (of_string "-0.3279"); ty=(of_string "8.3874"); tz=(of_string "0.3355") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "5.2416"); y = (of_string "-8.2422"); z = (of_string "2.8181") }, (* C5'  *)
      { x = (of_string "5.2050"); y = (of_string "-8.8128"); z = (of_string "1.8901") }, (* H5'  *)
      { x = (of_string "5.5368"); y = (of_string "-8.7738"); z = (of_string "3.7227") }, (* H5'' *)
      { x = (of_string "6.3232"); y = (of_string "-7.2037"); z = (of_string "2.6002") }, (* C4'  *)
      { x = (of_string "7.3048"); y = (of_string "-7.6757"); z = (of_string "2.5577") }, (* H4'  *)
      { x = (of_string "6.0635"); y = (of_string "-6.5092"); z = (of_string "1.3456") }, (* O4'  *)
      { x = (of_string "6.4697"); y = (of_string "-5.1547"); z = (of_string "1.4629") }, (* C1'  *)
      { x = (of_string "7.2354"); y = (of_string "-5.0043"); z = (of_string "0.7018") }, (* H1'  *)
      { x = (of_string "7.0856"); y = (of_string "-4.9610"); z = (of_string "2.8521") }, (* C2'  *)
      { x = (of_string "6.7777"); y = (of_string "-3.9935"); z = (of_string "3.2487") }, (* H2'' *)
      { x = (of_string "8.4627"); y = (of_string "-5.1992"); z = (of_string "2.7423") }, (* O2'  *)
      { x = (of_string "8.8693"); y = (of_string "-4.8638"); z = (of_string "1.9399") }, (* H2'  *)
      { x = (of_string "6.3877"); y = (of_string "-6.0809"); z = (of_string "3.6362") }, (* C3'  *)
      { x = (of_string "5.3770"); y = (of_string "-5.7562"); z = (of_string "3.8834") }, (* H3'  *)
      { x = (of_string "7.1024"); y = (of_string "-6.4754"); z = (of_string "4.7985") }, (* O3'  *)
      { x = (of_string "5.2764"); y = (of_string "-4.2883"); z = (of_string "1.2538") }, (* N1   *)
      { x = (of_string "3.8961"); y = (of_string "-3.0896"); z = (of_string "-0.1893") }, (* N3   *)
      { x = (of_string "5.0095"); y = (of_string "-3.8907"); z = (of_string "-0.0346") }, (* C2   *)
      { x = (of_string "3.0480"); y = (of_string "-2.6632"); z = (of_string "0.8116") }, (* C4   *)
      { x = (of_string "3.4093"); y = (of_string "-3.1310"); z = (of_string "2.1292") }, (* C5   *)
      { x = (of_string "4.4878"); y = (of_string "-3.9124"); z = (of_string "2.3088") }, (* C6 *)
      (C (
      { x = (of_string "2.0216"); y = (of_string "-1.8941"); z = (of_string "0.4804") }, (* N4   *)
      { x = (of_string "5.7005"); y = (of_string "-4.2164"); z = (of_string "-0.9842") }, (* O2   *)
      { x = (of_string "1.4067"); y = (of_string "-1.5873"); z = (of_string "1.2205") }, (* H41  *)
      { x = (of_string "1.8721"); y = (of_string "-1.6319"); z = (of_string "-0.4835") }, (* H42  *)
      { x = (of_string "2.8048"); y = (of_string "-2.8507"); z = (of_string "2.9918") }, (* H5   *)
      { x = (of_string "4.7491"); y = (of_string "-4.2593"); z = (of_string "3.3085") }) (* H6   *)
      )
    )

let rC05
  = N(
      {    a= (of_string "-0.6298"); b=(of_string "0.0246"); c=(of_string "0.7763"); (* dgf_base_tfo *)
           d= (of_string "-0.5226"); e= (of_string "-0.7529"); f= (of_string "-0.4001");
           g=(of_string "0.5746"); h= (of_string "-0.6577"); i=(of_string "0.4870");
           tx= (of_string "-0.0208"); ty= (of_string "-3.4598"); tz= (of_string "-9.6882") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "4.3825"); y = (of_string "-6.6585"); z = (of_string "4.0489") }, (* C5'  *)
      { x = (of_string "4.6841"); y = (of_string "-7.2019"); z = (of_string "4.9443") }, (* H5'  *)
      { x = (of_string "3.6189"); y = (of_string "-5.8889"); z = (of_string "4.1625") }, (* H5'' *)
      { x = (of_string "5.6255"); y = (of_string "-5.9175"); z = (of_string "3.5998") }, (* C4'  *)
      { x = (of_string "5.8732"); y = (of_string "-5.1228"); z = (of_string "4.3034") }, (* H4'  *)
      { x = (of_string "6.7337"); y = (of_string "-6.8605"); z = (of_string "3.5222") }, (* O4'  *)
      { x = (of_string "7.5932"); y = (of_string "-6.4923"); z = (of_string "2.4548") }, (* C1'  *)
      { x = (of_string "8.5661"); y = (of_string "-6.2983"); z = (of_string "2.9064") }, (* H1'  *)
      { x = (of_string "7.0527"); y = (of_string "-5.2012"); z = (of_string "1.8322") }, (* C2'  *)
      { x = (of_string "7.1627"); y = (of_string "-5.2525"); z = (of_string "0.7490") }, (* H2'' *)
      { x = (of_string "7.6666"); y = (of_string "-4.1249"); z = (of_string "2.4880") }, (* O2'  *)
      { x = (of_string "8.5944"); y = (of_string "-4.2543"); z = (of_string "2.6981") }, (* H2'  *)
      { x = (of_string "5.5661"); y = (of_string "-5.3029"); z = (of_string "2.2009") }, (* C3'  *)
      { x = (of_string "5.0841"); y = (of_string "-6.0018"); z = (of_string "1.5172") }, (* H3'  *)
      { x = (of_string "4.9062"); y = (of_string "-4.0452"); z = (of_string "2.2042") }, (* O3'  *)
      { x = (of_string "7.6298"); y = (of_string "-7.6136"); z = (of_string "1.4752") }, (* N1   *)
      { x = (of_string "8.5977"); y = (of_string "-9.5977"); z = (of_string "0.7329") }, (* N3   *)
      { x = (of_string "8.5951"); y = (of_string "-8.5745"); z = (of_string "1.6594") }, (* C2   *)
      { x = (of_string "7.7372"); y = (of_string "-9.7371"); z = (of_string "-0.3364") }, (* C4   *)
      { x = (of_string "6.7596"); y = (of_string "-8.6801"); z = (of_string "-0.4476") }, (* C5   *)
      { x = (of_string "6.7338"); y = (of_string "-7.6721"); z = (of_string "0.4408") }, (* C6 *)
      (C (
      { x = (of_string "7.8849"); y = (of_string "-10.7881"); z = (of_string "-1.1289") }, (* N4   *)
      { x = (of_string "9.3993"); y = (of_string "-8.5377"); z = (of_string "2.5743") }, (* O2   *)
      { x = (of_string "7.2499"); y = (of_string "-10.8809"); z = (of_string "-1.9088") }, (* H41  *)
      { x = (of_string "8.6122"); y = (of_string "-11.4649"); z = (of_string "-0.9468") }, (* H42  *)
      { x = (of_string "6.0317"); y = (of_string "-8.6941"); z = (of_string "-1.2588") }, (* H5   *)
      { x = (of_string "5.9901"); y = (of_string "-6.8809"); z = (of_string "0.3459") }) (* H6   *)
      )
    )

let rC06
  = N(
      {    a= (of_string "-0.9837"); b=(of_string "0.0476"); c= (of_string "-0.1733"); (* dgf_base_tfo *)
           d= (of_string "-0.1792"); e= (of_string "-0.3353"); f=(of_string "0.9249");
           g= (of_string "-0.0141"); h=(of_string "0.9409"); i=(of_string "0.3384");
           tx=(of_string "5.7793"); ty= (of_string "-5.2303"); tz=(of_string "4.5997") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "3.9938"); y = (of_string "-6.7042"); z = (of_string "1.9023") }, (* C5'  *)
      { x = (of_string "3.2332"); y = (of_string "-5.9343"); z = (of_string "2.0319") }, (* H5'  *)
      { x = (of_string "3.9666"); y = (of_string "-7.2863"); z = (of_string "0.9812") }, (* H5'' *)
      { x = (of_string "5.3098"); y = (of_string "-5.9546"); z = (of_string "1.8564") }, (* C4'  *)
      { x = (of_string "5.3863"); y = (of_string "-5.3702"); z = (of_string "0.9395") }, (* H4'  *)
      { x = (of_string "5.3851"); y = (of_string "-5.0642"); z = (of_string "3.0076") }, (* O4'  *)
      { x = (of_string "6.7315"); y = (of_string "-4.9724"); z = (of_string "3.4462") }, (* C1'  *)
      { x = (of_string "7.0033"); y = (of_string "-3.9202"); z = (of_string "3.3619") }, (* H1'  *)
      { x = (of_string "7.5997"); y = (of_string "-5.8018"); z = (of_string "2.4948") }, (* C2'  *)
      { x = (of_string "8.3627"); y = (of_string "-6.3254"); z = (of_string "3.0707") }, (* H2'' *)
      { x = (of_string "8.0410"); y = (of_string "-4.9501"); z = (of_string "1.4724") }, (* O2'  *)
      { x = (of_string "8.2781"); y = (of_string "-4.0644"); z = (of_string "1.7570") }, (* H2'  *)
      { x = (of_string "6.5701"); y = (of_string "-6.8129"); z = (of_string "1.9714") }, (* C3'  *)
      { x = (of_string "6.4186"); y = (of_string "-7.5809"); z = (of_string "2.7299") }, (* H3'  *)
      { x = (of_string "6.9357"); y = (of_string "-7.3841"); z = (of_string "0.7235") }, (* O3'  *)
      { x = (of_string "6.8024"); y = (of_string "-5.4718"); z = (of_string "4.8475") }, (* N1   *)
      { x = (of_string "6.6920"); y = (of_string "-5.0495"); z = (of_string "7.1354") }, (* N3   *)
      { x = (of_string "6.6201"); y = (of_string "-4.5500"); z = (of_string "5.8506") }, (* C2   *)
      { x = (of_string "6.9254"); y = (of_string "-6.3614"); z = (of_string "7.4926") }, (* C4   *)
      { x = (of_string "7.1046"); y = (of_string "-7.2543"); z = (of_string "6.3718") }, (* C5   *)
      { x = (of_string "7.0391"); y = (of_string "-6.7951"); z = (of_string "5.1106") }, (* C6 *)
      (C (
      { x = (of_string "6.9614"); y = (of_string "-6.6648"); z = (of_string "8.7815") }, (* N4   *)
      { x = (of_string "6.4083"); y = (of_string "-3.3696"); z = (of_string "5.6340") }, (* O2   *)
      { x = (of_string "7.1329"); y = (of_string "-7.6280"); z = (of_string "9.0324") }, (* H41  *)
      { x = (of_string "6.8204"); y = (of_string "-5.9469"); z = (of_string "9.4777") }, (* H42  *)
      { x = (of_string "7.2954"); y = (of_string "-8.3135"); z = (of_string "6.5440") }, (* H5   *)
      { x = (of_string "7.1753"); y = (of_string "-7.4798"); z = (of_string "4.2735") }) (* H6   *)
      )
    )

let rC07
  = N(
      {    a=(of_string "0.0033"); b=(of_string "0.2720"); c= (of_string "-0.9623"); (* dgf_base_tfo *)
           d=(of_string "0.3013"); e= (of_string "-0.9179"); f= (of_string "-0.2584");
           g= (of_string "-0.9535"); h= (of_string "-0.2891"); i= (of_string "-0.0850");
           tx=(of_string "43.0403"); ty=(of_string "13.7233"); tz=(of_string "34.5710") },
      {    a=(of_string "0.9187"); b=(of_string "0.2887"); c=(of_string "0.2694"); (* P_O3'_275_tfo *)
           d=(of_string "0.0302"); e= (of_string "-0.7316"); f=(of_string "0.6811");
           g=(of_string "0.3938"); h= (of_string "-0.6176"); i= (of_string "-0.6808");
           tx= (of_string "-48.4330"); ty=(of_string "26.3254"); tz=(of_string "13.6383") },
      {    a= (of_string "-0.1504"); b=(of_string "0.7744"); c= (of_string "-0.6145"); (* P_O3'_180_tfo *)
           d=(of_string "0.7581"); e=(of_string "0.4893"); f=(of_string "0.4311");
           g=(of_string "0.6345"); h= (of_string "-0.4010"); i= (of_string "-0.6607");
           tx= (of_string "-31.9784"); ty= (of_string "-13.4285"); tz=(of_string "44.9650") },
      {    a= (of_string "-0.6236"); b= (of_string "-0.7810"); c= (of_string "-0.0337"); (* P_O3'_60_tfo *)
           d= (of_string "-0.6890"); e=(of_string "0.5694"); f= (of_string "-0.4484");
           g=(of_string "0.3694"); h= (of_string "-0.2564"); i= (of_string "-0.8932");
           tx=(of_string "12.1105"); ty=(of_string "30.8774"); tz=(of_string "46.0946") },
      { x = (of_string "33.3400"); y = (of_string "11.0980"); z = (of_string "46.1750") }, (* P    *)
      { x = (of_string "34.5130"); y = (of_string "10.2320"); z = (of_string "46.4660") }, (* O1P  *)
      { x = (of_string "33.4130"); y = (of_string "12.3960"); z = (of_string "46.9340") }, (* O2P  *)
      { x = (of_string "31.9810"); y = (of_string "10.3390"); z = (of_string "46.4820") }, (* O5'  *)
      { x = (of_string "30.8152"); y = (of_string "11.1619"); z = (of_string "46.2003") }, (* C5'  *)
      { x = (of_string "30.4519"); y = (of_string "10.9454"); z = (of_string "45.1957") }, (* H5'  *)
      { x = (of_string "31.0379"); y = (of_string "12.2016"); z = (of_string "46.4400") }, (* H5'' *)
      { x = (of_string "29.7081"); y = (of_string "10.7448"); z = (of_string "47.1428") }, (* C4'  *)
      { x = (of_string "28.8710"); y = (of_string "11.4416"); z = (of_string "47.0982") }, (* H4'  *)
      { x = (of_string "29.2550"); y = (of_string "9.4394"); z = (of_string "46.8162") }, (* O4'  *)
      { x = (of_string "29.3907"); y = (of_string "8.5625"); z = (of_string "47.9460") }, (* C1'  *)
      { x = (of_string "28.4416"); y = (of_string "8.5669"); z = (of_string "48.4819") }, (* H1'  *)
      { x = (of_string "30.4468"); y = (of_string "9.2031"); z = (of_string "48.7952") }, (* C2'  *)
      { x = (of_string "31.4222"); y = (of_string "8.9651"); z = (of_string "48.3709") }, (* H2'' *)
      { x = (of_string "30.3701"); y = (of_string "8.9157"); z = (of_string "50.1624") }, (* O2'  *)
      { x = (of_string "30.0652"); y = (of_string "8.0304"); z = (of_string "50.3740") }, (* H2'  *)
      { x = (of_string "30.1622"); y = (of_string "10.6879"); z = (of_string "48.6120") }, (* C3'  *)
      { x = (of_string "31.0952"); y = (of_string "11.2399"); z = (of_string "48.7254") }, (* H3'  *)
      { x = (of_string "29.1076"); y = (of_string "11.1535"); z = (of_string "49.4702") }, (* O3'  *)
      { x = (of_string "29.7883"); y = (of_string "7.2209"); z = (of_string "47.5235") }, (* N1   *)
      { x = (of_string "29.1825"); y = (of_string "5.0438"); z = (of_string "46.8275") }, (* N3   *)
      { x = (of_string "28.8008"); y = (of_string "6.2912"); z = (of_string "47.2263") }, (* C2   *)
      { x = (of_string "30.4888"); y = (of_string "4.6890"); z = (of_string "46.7186") }, (* C4   *)
      { x = (of_string "31.5034"); y = (of_string "5.6405"); z = (of_string "47.0249") }, (* C5   *)
      { x = (of_string "31.1091"); y = (of_string "6.8691"); z = (of_string "47.4156") }, (* C6 *)
      (C (
      { x = (of_string "30.8109"); y = (of_string "3.4584"); z = (of_string "46.3336") }, (* N4   *)
      { x = (of_string "27.6171"); y = (of_string "6.5989"); z = (of_string "47.3189") }, (* O2   *)
      { x = (of_string "31.7923"); y = (of_string "3.2301"); z = (of_string "46.2638") }, (* H41  *)
      { x = (of_string "30.0880"); y = (of_string "2.7857"); z = (of_string "46.1215") }, (* H42  *)
      { x = (of_string "32.5542"); y = (of_string "5.3634"); z = (of_string "46.9395") }, (* H5   *)
      { x = (of_string "31.8523"); y = (of_string "7.6279"); z = (of_string "47.6603") }) (* H6   *)
      )
    )

let rC08
  = N(
      {    a=(of_string "0.0797"); b= (of_string "-0.6026"); c= (of_string "-0.7941"); (* dgf_base_tfo *)
           d=(of_string "0.7939"); e=(of_string "0.5201"); f= (of_string "-0.3150");
           g=(of_string "0.6028"); h= (of_string "-0.6054"); i=(of_string "0.5198");
           tx= (of_string "-36.8341"); ty=(of_string "41.5293"); tz=(of_string "1.6628") },
      {    a=(of_string "0.9187"); b=(of_string "0.2887"); c=(of_string "0.2694"); (* P_O3'_275_tfo *)
           d=(of_string "0.0302"); e= (of_string "-0.7316"); f=(of_string "0.6811");
           g=(of_string "0.3938"); h= (of_string "-0.6176"); i= (of_string "-0.6808");
           tx= (of_string "-48.4330"); ty=(of_string "26.3254"); tz=(of_string "13.6383") },
      {    a= (of_string "-0.1504"); b=(of_string "0.7744"); c= (of_string "-0.6145"); (* P_O3'_180_tfo *)
           d=(of_string "0.7581"); e=(of_string "0.4893"); f=(of_string "0.4311");
           g=(of_string "0.6345"); h= (of_string "-0.4010"); i= (of_string "-0.6607");
           tx= (of_string "-31.9784"); ty= (of_string "-13.4285"); tz=(of_string "44.9650") },
      {    a= (of_string "-0.6236"); b= (of_string "-0.7810"); c= (of_string "-0.0337"); (* P_O3'_60_tfo *)
           d= (of_string "-0.6890"); e=(of_string "0.5694"); f= (of_string "-0.4484");
           g=(of_string "0.3694"); h= (of_string "-0.2564"); i= (of_string "-0.8932");
           tx=(of_string "12.1105"); ty=(of_string "30.8774"); tz=(of_string "46.0946") },
      { x = (of_string "33.3400"); y = (of_string "11.0980"); z = (of_string "46.1750") }, (* P    *)
      { x = (of_string "34.5130"); y = (of_string "10.2320"); z = (of_string "46.4660") }, (* O1P  *)
      { x = (of_string "33.4130"); y = (of_string "12.3960"); z = (of_string "46.9340") }, (* O2P  *)
      { x = (of_string "31.9810"); y = (of_string "10.3390"); z = (of_string "46.4820") }, (* O5'  *)
      { x = (of_string "31.8779"); y = (of_string "9.9369"); z = (of_string "47.8760") }, (* C5'  *)
      { x = (of_string "31.3239"); y = (of_string "10.6931"); z = (of_string "48.4322") }, (* H5'  *)
      { x = (of_string "32.8647"); y = (of_string "9.6624"); z = (of_string "48.2489") }, (* H5'' *)
      { x = (of_string "31.0429"); y = (of_string "8.6773"); z = (of_string "47.9401") }, (* C4'  *)
      { x = (of_string "31.0779"); y = (of_string "8.2331"); z = (of_string "48.9349") }, (* H4'  *)
      { x = (of_string "29.6956"); y = (of_string "8.9669"); z = (of_string "47.5983") }, (* O4'  *)
      { x = (of_string "29.2784"); y = (of_string "8.1700"); z = (of_string "46.4782") }, (* C1'  *)
      { x = (of_string "28.8006"); y = (of_string "7.2731"); z = (of_string "46.8722") }, (* H1'  *)
      { x = (of_string "30.5544"); y = (of_string "7.7940"); z = (of_string "45.7875") }, (* C2'  *)
      { x = (of_string "30.8837"); y = (of_string "8.6410"); z = (of_string "45.1856") }, (* H2'' *)
      { x = (of_string "30.5100"); y = (of_string "6.6007"); z = (of_string "45.0582") }, (* O2'  *)
      { x = (of_string "29.6694"); y = (of_string "6.4168"); z = (of_string "44.6326") }, (* H2'  *)
      { x = (of_string "31.5146"); y = (of_string "7.5954"); z = (of_string "46.9527") }, (* C3'  *)
      { x = (of_string "32.5255"); y = (of_string "7.8261"); z = (of_string "46.6166") }, (* H3'  *)
      { x = (of_string "31.3876"); y = (of_string "6.2951"); z = (of_string "47.5516") }, (* O3'  *)
      { x = (of_string "28.3976"); y = (of_string "8.9302"); z = (of_string "45.5933") }, (* N1   *)
      { x = (of_string "26.2155"); y = (of_string "9.6135"); z = (of_string "44.9910") }, (* N3   *)
      { x = (of_string "27.0281"); y = (of_string "8.8961"); z = (of_string "45.8192") }, (* C2   *)
      { x = (of_string "26.7044"); y = (of_string "10.3489"); z = (of_string "43.9595") }, (* C4   *)
      { x = (of_string "28.1088"); y = (of_string "10.3837"); z = (of_string "43.7247") }, (* C5   *)
      { x = (of_string "28.8978"); y = (of_string "9.6708"); z = (of_string "44.5535") }, (* C6 *)
      (C (
      { x = (of_string "25.8715"); y = (of_string "11.0249"); z = (of_string "43.1749") }, (* N4   *)
      { x = (of_string "26.5733"); y = (of_string "8.2371"); z = (of_string "46.7484") }, (* O2   *)
      { x = (of_string "26.2707"); y = (of_string "11.5609"); z = (of_string "42.4177") }, (* H41  *)
      { x = (of_string "24.8760"); y = (of_string "10.9939"); z = (of_string "43.3427") }, (* H42  *)
      { x = (of_string "28.5089"); y = (of_string "10.9722"); z = (of_string "42.8990") }, (* H5   *)
      { x = (of_string "29.9782"); y = (of_string "9.6687"); z = (of_string "44.4097") }) (* H6   *)
      )
    )

let rC09
  = N(
      {    a=(of_string "0.8727"); b=(of_string "0.4760"); c= (of_string "-0.1091"); (* dgf_base_tfo *)
           d= (of_string "-0.4188"); e=(of_string "0.6148"); f= (of_string "-0.6682");
           g= (of_string "-0.2510"); h=(of_string "0.6289"); i=(of_string "0.7359");
           tx= (of_string "-8.1687"); ty= (of_string "-52.0761"); tz= (of_string "-25.0726") },
      {    a=(of_string "0.9187"); b=(of_string "0.2887"); c=(of_string "0.2694"); (* P_O3'_275_tfo *)
           d=(of_string "0.0302"); e= (of_string "-0.7316"); f=(of_string "0.6811");
           g=(of_string "0.3938"); h= (of_string "-0.6176"); i= (of_string "-0.6808");
           tx= (of_string "-48.4330"); ty=(of_string "26.3254"); tz=(of_string "13.6383") },
      {    a= (of_string "-0.1504"); b=(of_string "0.7744"); c= (of_string "-0.6145"); (* P_O3'_180_tfo *)
           d=(of_string "0.7581"); e=(of_string "0.4893"); f=(of_string "0.4311");
           g=(of_string "0.6345"); h= (of_string "-0.4010"); i= (of_string "-0.6607");
           tx= (of_string "-31.9784"); ty= (of_string "-13.4285"); tz=(of_string "44.9650") },
      {    a= (of_string "-0.6236"); b= (of_string "-0.7810"); c= (of_string "-0.0337"); (* P_O3'_60_tfo *)
           d= (of_string "-0.6890"); e=(of_string "0.5694"); f= (of_string "-0.4484");
           g=(of_string "0.3694"); h= (of_string "-0.2564"); i= (of_string "-0.8932");
           tx=(of_string "12.1105"); ty=(of_string "30.8774"); tz=(of_string "46.0946") },
      { x = (of_string "33.3400"); y = (of_string "11.0980"); z = (of_string "46.1750") }, (* P    *)
      { x = (of_string "34.5130"); y = (of_string "10.2320"); z = (of_string "46.4660") }, (* O1P  *)
      { x = (of_string "33.4130"); y = (of_string "12.3960"); z = (of_string "46.9340") }, (* O2P  *)
      { x = (of_string "31.9810"); y = (of_string "10.3390"); z = (of_string "46.4820") }, (* O5'  *)
      { x = (of_string "30.8152"); y = (of_string "11.1619"); z = (of_string "46.2003") }, (* C5'  *)
      { x = (of_string "30.4519"); y = (of_string "10.9454"); z = (of_string "45.1957") }, (* H5'  *)
      { x = (of_string "31.0379"); y = (of_string "12.2016"); z = (of_string "46.4400") }, (* H5'' *)
      { x = (of_string "29.7081"); y = (of_string "10.7448"); z = (of_string "47.1428") }, (* C4'  *)
      { x = (of_string "29.4506"); y = (of_string "9.6945"); z = (of_string "47.0059") }, (* H4'  *)
      { x = (of_string "30.1045"); y = (of_string "10.9634"); z = (of_string "48.4885") }, (* O4'  *)
      { x = (of_string "29.1794"); y = (of_string "11.8418"); z = (of_string "49.1490") }, (* C1'  *)
      { x = (of_string "28.4388"); y = (of_string "11.2210"); z = (of_string "49.6533") }, (* H1'  *)
      { x = (of_string "28.5211"); y = (of_string "12.6008"); z = (of_string "48.0367") }, (* C2'  *)
      { x = (of_string "29.1947"); y = (of_string "13.3949"); z = (of_string "47.7147") }, (* H2'' *)
      { x = (of_string "27.2316"); y = (of_string "13.0683"); z = (of_string "48.3134") }, (* O2'  *)
      { x = (of_string "27.0851"); y = (of_string "13.3391"); z = (of_string "49.2227") }, (* H2'  *)
      { x = (of_string "28.4131"); y = (of_string "11.5507"); z = (of_string "46.9391") }, (* C3'  *)
      { x = (of_string "28.4451"); y = (of_string "12.0512"); z = (of_string "45.9713") }, (* H3'  *)
      { x = (of_string "27.2707"); y = (of_string "10.6955"); z = (of_string "47.1097") }, (* O3'  *)
      { x = (of_string "29.8751"); y = (of_string "12.7405"); z = (of_string "50.0682") }, (* N1   *)
      { x = (of_string "30.7172"); y = (of_string "13.1841"); z = (of_string "52.2328") }, (* N3   *)
      { x = (of_string "30.0617"); y = (of_string "12.3404"); z = (of_string "51.3847") }, (* C2   *)
      { x = (of_string "31.1834"); y = (of_string "14.3941"); z = (of_string "51.8297") }, (* C4   *)
      { x = (of_string "30.9913"); y = (of_string "14.8074"); z = (of_string "50.4803") }, (* C5   *)
      { x = (of_string "30.3434"); y = (of_string "13.9610"); z = (of_string "49.6548") }, (* C6 *)
      (C (
      { x = (of_string "31.8090"); y = (of_string "15.1847"); z = (of_string "52.6957") }, (* N4   *)
      { x = (of_string "29.6470"); y = (of_string "11.2494"); z = (of_string "51.7616") }, (* O2   *)
      { x = (of_string "32.1422"); y = (of_string "16.0774"); z = (of_string "52.3606") }, (* H41  *)
      { x = (of_string "31.9392"); y = (of_string "14.8893"); z = (of_string "53.6527") }, (* H42  *)
      { x = (of_string "31.3632"); y = (of_string "15.7771"); z = (of_string "50.1491") }, (* H5   *)
      { x = (of_string "30.1742"); y = (of_string "14.2374"); z = (of_string "48.6141") }) (* H6   *)
      )
    )

let rC10
  = N(
      {    a=(of_string "0.1549"); b=(of_string "0.8710"); c= (of_string "-0.4663"); (* dgf_base_tfo *)
           d=(of_string "0.6768"); e= (of_string "-0.4374"); f= (of_string "-0.5921");
           g= (of_string "-0.7197"); h= (of_string "-0.2239"); i= (of_string "-0.6572");
           tx=(of_string "25.2447"); ty= (of_string "-14.1920"); tz=(of_string "50.3201") },
      {    a=(of_string "0.9187"); b=(of_string "0.2887"); c=(of_string "0.2694"); (* P_O3'_275_tfo *)
           d=(of_string "0.0302"); e= (of_string "-0.7316"); f=(of_string "0.6811");
           g=(of_string "0.3938"); h= (of_string "-0.6176"); i= (of_string "-0.6808");
           tx= (of_string "-48.4330"); ty=(of_string "26.3254"); tz=(of_string "13.6383") },
      {    a= (of_string "-0.1504"); b=(of_string "0.7744"); c= (of_string "-0.6145"); (* P_O3'_180_tfo *)
           d=(of_string "0.7581"); e=(of_string "0.4893"); f=(of_string "0.4311");
           g=(of_string "0.6345"); h= (of_string "-0.4010"); i= (of_string "-0.6607");
           tx= (of_string "-31.9784"); ty= (of_string "-13.4285"); tz=(of_string "44.9650") },
      {    a= (of_string "-0.6236"); b= (of_string "-0.7810"); c= (of_string "-0.0337"); (* P_O3'_60_tfo *)
           d= (of_string "-0.6890"); e=(of_string "0.5694"); f= (of_string "-0.4484");
           g=(of_string "0.3694"); h= (of_string "-0.2564"); i= (of_string "-0.8932");
           tx=(of_string "12.1105"); ty=(of_string "30.8774"); tz=(of_string "46.0946") },
      { x = (of_string "33.3400"); y = (of_string "11.0980"); z = (of_string "46.1750") }, (* P    *)
      { x = (of_string "34.5130"); y = (of_string "10.2320"); z = (of_string "46.4660") }, (* O1P  *)
      { x = (of_string "33.4130"); y = (of_string "12.3960"); z = (of_string "46.9340") }, (* O2P  *)
      { x = (of_string "31.9810"); y = (of_string "10.3390"); z = (of_string "46.4820") }, (* O5'  *)
      { x = (of_string "31.8779"); y = (of_string "9.9369"); z = (of_string "47.8760") }, (* C5'  *)
      { x = (of_string "31.3239"); y = (of_string "10.6931"); z = (of_string "48.4322") }, (* H5'  *)
      { x = (of_string "32.8647"); y = (of_string "9.6624"); z = (of_string "48.2489") }, (* H5'' *)
      { x = (of_string "31.0429"); y = (of_string "8.6773"); z = (of_string "47.9401") }, (* C4'  *)
      { x = (of_string "30.0440"); y = (of_string "8.8473"); z = (of_string "47.5383") }, (* H4'  *)
      { x = (of_string "31.6749"); y = (of_string "7.6351"); z = (of_string "47.2119") }, (* O4'  *)
      { x = (of_string "31.9159"); y = (of_string "6.5022"); z = (of_string "48.0616") }, (* C1'  *)
      { x = (of_string "31.0691"); y = (of_string "5.8243"); z = (of_string "47.9544") }, (* H1'  *)
      { x = (of_string "31.9300"); y = (of_string "7.0685"); z = (of_string "49.4493") }, (* C2'  *)
      { x = (of_string "32.9024"); y = (of_string "7.5288"); z = (of_string "49.6245") }, (* H2'' *)
      { x = (of_string "31.5672"); y = (of_string "6.1750"); z = (of_string "50.4632") }, (* O2'  *)
      { x = (of_string "31.8416"); y = (of_string "5.2663"); z = (of_string "50.3200") }, (* H2'  *)
      { x = (of_string "30.8618"); y = (of_string "8.1514"); z = (of_string "49.3749") }, (* C3'  *)
      { x = (of_string "31.1122"); y = (of_string "8.9396"); z = (of_string "50.0850") }, (* H3'  *)
      { x = (of_string "29.5351"); y = (of_string "7.6245"); z = (of_string "49.5409") }, (* O3'  *)
      { x = (of_string "33.1890"); y = (of_string "5.8629"); z = (of_string "47.7343") }, (* N1   *)
      { x = (of_string "34.4004"); y = (of_string "4.2636"); z = (of_string "46.4828") }, (* N3   *)
      { x = (of_string "33.2062"); y = (of_string "4.8497"); z = (of_string "46.7851") }, (* C2   *)
      { x = (of_string "35.5600"); y = (of_string "4.6374"); z = (of_string "47.0822") }, (* C4   *)
      { x = (of_string "35.5444"); y = (of_string "5.6751"); z = (of_string "48.0577") }, (* C5   *)
      { x = (of_string "34.3565"); y = (of_string "6.2450"); z = (of_string "48.3432") }, (* C6 *)
      (C (
      { x = (of_string "36.6977"); y = (of_string "4.0305"); z = (of_string "46.7598") }, (* N4   *)
      { x = (of_string "32.1661"); y = (of_string "4.5034"); z = (of_string "46.2348") }, (* O2   *)
      { x = (of_string "37.5405"); y = (of_string "4.3347"); z = (of_string "47.2259") }, (* H41  *)
      { x = (of_string "36.7033"); y = (of_string "3.2923"); z = (of_string "46.0706") }, (* H42  *)
      { x = (of_string "36.4713"); y = (of_string "5.9811"); z = (of_string "48.5428") }, (* H5   *)
      { x = (of_string "34.2986"); y = (of_string "7.0426"); z = (of_string "49.0839") }) (* H6   *)
      )
    )

let rCs = [rC01;rC02;rC03;rC04;rC05;rC06;rC07;rC08;rC09;rC10]

let rG
  = N(
      {    a= (of_string "-0.0018"); b= (of_string "-0.8207"); c=(of_string "0.5714"); (* dgf_base_tfo *)
           d=(of_string "0.2679"); e= (of_string "-0.5509"); f= (of_string "-0.7904");
           g=(of_string "0.9634"); h=(of_string "0.1517"); i=(of_string "0.2209");
           tx=(of_string "0.0073"); ty=(of_string "8.4030"); tz=(of_string "0.6232") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "5.4550"); y = (of_string "8.2120"); z = (of_string "-2.8810") }, (* C5'  *)
      { x = (of_string "5.4546"); y = (of_string "8.8508"); z = (of_string "-1.9978") }, (* H5'  *)
      { x = (of_string "5.7588"); y = (of_string "8.6625"); z = (of_string "-3.8259") }, (* H5'' *)
      { x = (of_string "6.4970"); y = (of_string "7.1480"); z = (of_string "-2.5980") }, (* C4'  *)
      { x = (of_string "7.4896"); y = (of_string "7.5919"); z = (of_string "-2.5214") }, (* H4'  *)
      { x = (of_string "6.1630"); y = (of_string "6.4860"); z = (of_string "-1.3440") }, (* O4'  *)
      { x = (of_string "6.5400"); y = (of_string "5.1200"); z = (of_string "-1.4190") }, (* C1'  *)
      { x = (of_string "7.2763"); y = (of_string "4.9681"); z = (of_string "-0.6297") }, (* H1'  *)
      { x = (of_string "7.1940"); y = (of_string "4.8830"); z = (of_string "-2.7770") }, (* C2'  *)
      { x = (of_string "6.8667"); y = (of_string "3.9183"); z = (of_string "-3.1647") }, (* H2'' *)
      { x = (of_string "8.5860"); y = (of_string "5.0910"); z = (of_string "-2.6140") }, (* O2'  *)
      { x = (of_string "8.9510"); y = (of_string "4.7626"); z = (of_string "-1.7890") }, (* H2'  *)
      { x = (of_string "6.5720"); y = (of_string "6.0040"); z = (of_string "-3.6090") }, (* C3'  *)
      { x = (of_string "5.5636"); y = (of_string "5.7066"); z = (of_string "-3.8966") }, (* H3'  *)
      { x = (of_string "7.3801"); y = (of_string "6.3562"); z = (of_string "-4.7350") }, (* O3'  *)
      { x = (of_string "4.7150"); y = (of_string "0.4910"); z = (of_string "-0.1360") }, (* N1   *)
      { x = (of_string "6.3490"); y = (of_string "2.1730"); z = (of_string "-0.6020") }, (* N3   *)
      { x = (of_string "5.9530"); y = (of_string "0.9650"); z = (of_string "-0.2670") }, (* C2   *)
      { x = (of_string "5.2900"); y = (of_string "2.9790"); z = (of_string "-0.8260") }, (* C4   *)
      { x = (of_string "3.9720"); y = (of_string "2.6390"); z = (of_string "-0.7330") }, (* C5   *)
      { x = (of_string "3.6770"); y = (of_string "1.3160"); z = (of_string "-0.3660") }, (* C6 *)
      (G (
      { x = (of_string "6.8426"); y = (of_string "0.0056"); z = (of_string "-0.0019") }, (* N2   *)
      { x = (of_string "3.1660"); y = (of_string "3.7290"); z = (of_string "-1.0360") }, (* N7   *)
      { x = (of_string "5.3170"); y = (of_string "4.2990"); z = (of_string "-1.1930") }, (* N9   *)
      { x = (of_string "4.0100"); y = (of_string "4.6780"); z = (of_string "-1.2990") }, (* C8   *)
      { x = (of_string "2.4280"); y = (of_string "0.8450"); z = (of_string "-0.2360") }, (* O6   *)
      { x = (of_string "4.6151"); y = (of_string "-0.4677"); z = (of_string "0.1305") }, (* H1   *)
      { x = (of_string "6.6463"); y = (of_string "-0.9463"); z = (of_string "0.2729") }, (* H21  *)
      { x = (of_string "7.8170"); y = (of_string "0.2642"); z = (of_string "-0.0640") }, (* H22  *)
      { x = (of_string "3.4421"); y = (of_string "5.5744"); z = (of_string "-1.5482") }) (* H8   *)
      )
    )

let rG01
  = N(
      {    a= (of_string "-0.0043"); b= (of_string "-0.8175"); c=(of_string "0.5759"); (* dgf_base_tfo *)
           d=(of_string "0.2617"); e= (of_string "-0.5567"); f= (of_string "-0.7884");
           g=(of_string "0.9651"); h=(of_string "0.1473"); i=(of_string "0.2164");
           tx=(of_string "0.0359"); ty=(of_string "8.3929"); tz=(of_string "0.5532") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "5.4352"); y = (of_string "8.2183"); z = (of_string "-2.7757") }, (* C5'  *)
      { x = (of_string "5.3830"); y = (of_string "8.7883"); z = (of_string "-1.8481") }, (* H5'  *)
      { x = (of_string "5.7729"); y = (of_string "8.7436"); z = (of_string "-3.6691") }, (* H5'' *)
      { x = (of_string "6.4830"); y = (of_string "7.1518"); z = (of_string "-2.5252") }, (* C4'  *)
      { x = (of_string "7.4749"); y = (of_string "7.5972"); z = (of_string "-2.4482") }, (* H4'  *)
      { x = (of_string "6.1626"); y = (of_string "6.4620"); z = (of_string "-1.2827") }, (* O4'  *)
      { x = (of_string "6.5431"); y = (of_string "5.0992"); z = (of_string "-1.3905") }, (* C1'  *)
      { x = (of_string "7.2871"); y = (of_string "4.9328"); z = (of_string "-0.6114") }, (* H1'  *)
      { x = (of_string "7.1852"); y = (of_string "4.8935"); z = (of_string "-2.7592") }, (* C2'  *)
      { x = (of_string "6.8573"); y = (of_string "3.9363"); z = (of_string "-3.1645") }, (* H2'' *)
      { x = (of_string "8.5780"); y = (of_string "5.1025"); z = (of_string "-2.6046") }, (* O2'  *)
      { x = (of_string "8.9516"); y = (of_string "4.7577"); z = (of_string "-1.7902") }, (* H2'  *)
      { x = (of_string "6.5522"); y = (of_string "6.0300"); z = (of_string "-3.5612") }, (* C3'  *)
      { x = (of_string "5.5420"); y = (of_string "5.7356"); z = (of_string "-3.8459") }, (* H3'  *)
      { x = (of_string "7.3487"); y = (of_string "6.4089"); z = (of_string "-4.6867") }, (* O3'  *)
      { x = (of_string "4.7442"); y = (of_string "0.4514"); z = (of_string "-0.1390") }, (* N1   *)
      { x = (of_string "6.3687"); y = (of_string "2.1459"); z = (of_string "-0.5926") }, (* N3   *)
      { x = (of_string "5.9795"); y = (of_string "0.9335"); z = (of_string "-0.2657") }, (* C2   *)
      { x = (of_string "5.3052"); y = (of_string "2.9471"); z = (of_string "-0.8125") }, (* C4   *)
      { x = (of_string "3.9891"); y = (of_string "2.5987"); z = (of_string "-0.7230") }, (* C5   *)
      { x = (of_string "3.7016"); y = (of_string "1.2717"); z = (of_string "-0.3647") }, (* C6 *)
      (G (
      { x = (of_string "6.8745"); y = (of_string "-0.0224"); z = (of_string "-0.0058") }, (* N2   *)
      { x = (of_string "3.1770"); y = (of_string "3.6859"); z = (of_string "-1.0198") }, (* N7   *)
      { x = (of_string "5.3247"); y = (of_string "4.2695"); z = (of_string "-1.1710") }, (* N9   *)
      { x = (of_string "4.0156"); y = (of_string "4.6415"); z = (of_string "-1.2759") }, (* C8   *)
      { x = (of_string "2.4553"); y = (of_string "0.7925"); z = (of_string "-0.2390") }, (* O6   *)
      { x = (of_string "4.6497"); y = (of_string "-0.5095"); z = (of_string "0.1212") }, (* H1   *)
      { x = (of_string "6.6836"); y = (of_string "-0.9771"); z = (of_string "0.2627") }, (* H21  *)
      { x = (of_string "7.8474"); y = (of_string "0.2424"); z = (of_string "-0.0653") }, (* H22  *)
      { x = (of_string "3.4426"); y = (of_string "5.5361"); z = (of_string "-1.5199") }) (* H8   *)
      )
    )

let rG02
  = N(
      {    a=(of_string "0.5566"); b=(of_string "0.0449"); c=(of_string "0.8296"); (* dgf_base_tfo *)
           d=(of_string "0.5125"); e=(of_string "0.7673"); f= (of_string "-0.3854");
           g= (of_string "-0.6538"); h=(of_string "0.6397"); i=(of_string "0.4041");
           tx= (of_string "-9.1161"); ty= (of_string "-3.7679"); tz= (of_string "-2.9968") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "4.5778"); y = (of_string "6.6594"); z = (of_string "-4.0364") }, (* C5'  *)
      { x = (of_string "4.9220"); y = (of_string "7.1963"); z = (of_string "-4.9204") }, (* H5'  *)
      { x = (of_string "3.7996"); y = (of_string "5.9091"); z = (of_string "-4.1764") }, (* H5'' *)
      { x = (of_string "5.7873"); y = (of_string "5.8869"); z = (of_string "-3.5482") }, (* C4'  *)
      { x = (of_string "6.0405"); y = (of_string "5.0875"); z = (of_string "-4.2446") }, (* H4'  *)
      { x = (of_string "6.9135"); y = (of_string "6.8036"); z = (of_string "-3.4310") }, (* O4'  *)
      { x = (of_string "7.7293"); y = (of_string "6.4084"); z = (of_string "-2.3392") }, (* C1'  *)
      { x = (of_string "8.7078"); y = (of_string "6.1815"); z = (of_string "-2.7624") }, (* H1'  *)
      { x = (of_string "7.1305"); y = (of_string "5.1418"); z = (of_string "-1.7347") }, (* C2'  *)
      { x = (of_string "7.2040"); y = (of_string "5.1982"); z = (of_string "-0.6486") }, (* H2'' *)
      { x = (of_string "7.7417"); y = (of_string "4.0392"); z = (of_string "-2.3813") }, (* O2'  *)
      { x = (of_string "8.6785"); y = (of_string "4.1443"); z = (of_string "-2.5630") }, (* H2'  *)
      { x = (of_string "5.6666"); y = (of_string "5.2728"); z = (of_string "-2.1536") }, (* C3'  *)
      { x = (of_string "5.1747"); y = (of_string "5.9805"); z = (of_string "-1.4863") }, (* H3'  *)
      { x = (of_string "4.9997"); y = (of_string "4.0086"); z = (of_string "-2.1973") }, (* O3'  *)
      { x = (of_string "10.3245"); y = (of_string "8.5459"); z = (of_string "1.5467") }, (* N1   *)
      { x = (of_string "9.8051"); y = (of_string "6.9432"); z = (of_string "-0.1497") }, (* N3   *)
      { x = (of_string "10.5175"); y = (of_string "7.4328"); z = (of_string "0.8408") }, (* C2   *)
      { x = (of_string "8.7523"); y = (of_string "7.7422"); z = (of_string "-0.4228") }, (* C4   *)
      { x = (of_string "8.4257"); y = (of_string "8.9060"); z = (of_string "0.2099") }, (* C5   *)
      { x = (of_string "9.2665"); y = (of_string "9.3242"); z = (of_string "1.2540") }, (* C6 *)
      (G (
      { x = (of_string "11.6077"); y = (of_string "6.7966"); z = (of_string "1.2752") }, (* N2   *)
      { x = (of_string "7.2750"); y = (of_string "9.4537"); z = (of_string "-0.3428") }, (* N7   *)
      { x = (of_string "7.7962"); y = (of_string "7.5519"); z = (of_string "-1.3859") }, (* N9   *)
      { x = (of_string "6.9479"); y = (of_string "8.6157"); z = (of_string "-1.2771") }, (* C8   *)
      { x = (of_string "9.0664"); y = (of_string "10.4462"); z = (of_string "1.9610") }, (* O6   *)
      { x = (of_string "10.9838"); y = (of_string "8.7524"); z = (of_string "2.2697") }, (* H1   *)
      { x = (of_string "12.2274"); y = (of_string "7.0896"); z = (of_string "2.0170") }, (* H21  *)
      { x = (of_string "11.8502"); y = (of_string "5.9398"); z = (of_string "0.7984") }, (* H22  *)
      { x = (of_string "6.0430"); y = (of_string "8.9853"); z = (of_string "-1.7594") }) (* H8   *)
      )
    )

let rG03
  = N(
      {    a= (of_string "-0.5021"); b=(of_string "0.0731"); c=(of_string "0.8617"); (* dgf_base_tfo *)
           d= (of_string "-0.8112"); e=(of_string "0.3054"); f= (of_string "-0.4986");
           g= (of_string "-0.2996"); h= (of_string "-0.9494"); i= (of_string "-0.0940");
           tx=(of_string "6.4273"); ty= (of_string "-5.1944"); tz= (of_string "-3.7807") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "4.1214"); y = (of_string "6.7116"); z = (of_string "-1.9049") }, (* C5'  *)
      { x = (of_string "3.3465"); y = (of_string "5.9610"); z = (of_string "-2.0607") }, (* H5'  *)
      { x = (of_string "4.0789"); y = (of_string "7.2928"); z = (of_string "-0.9837") }, (* H5'' *)
      { x = (of_string "5.4170"); y = (of_string "5.9293"); z = (of_string "-1.8186") }, (* C4'  *)
      { x = (of_string "5.4506"); y = (of_string "5.3400"); z = (of_string "-0.9023") }, (* H4'  *)
      { x = (of_string "5.5067"); y = (of_string "5.0417"); z = (of_string "-2.9703") }, (* O4'  *)
      { x = (of_string "6.8650"); y = (of_string "4.9152"); z = (of_string "-3.3612") }, (* C1'  *)
      { x = (of_string "7.1090"); y = (of_string "3.8577"); z = (of_string "-3.2603") }, (* H1'  *)
      { x = (of_string "7.7152"); y = (of_string "5.7282"); z = (of_string "-2.3894") }, (* C2'  *)
      { x = (of_string "8.5029"); y = (of_string "6.2356"); z = (of_string "-2.9463") }, (* H2'' *)
      { x = (of_string "8.1036"); y = (of_string "4.8568"); z = (of_string "-1.3419") }, (* O2'  *)
      { x = (of_string "8.3270"); y = (of_string "3.9651"); z = (of_string "-1.6184") }, (* H2'  *)
      { x = (of_string "6.7003"); y = (of_string "6.7565"); z = (of_string "-1.8911") }, (* C3'  *)
      { x = (of_string "6.5898"); y = (of_string "7.5329"); z = (of_string "-2.6482") }, (* H3'  *)
      { x = (of_string "7.0505"); y = (of_string "7.2878"); z = (of_string "-0.6105") }, (* O3'  *)
      { x = (of_string "9.6740"); y = (of_string "4.7656"); z = (of_string "-7.6614") }, (* N1   *)
      { x = (of_string "9.0739"); y = (of_string "4.3013"); z = (of_string "-5.3941") }, (* N3   *)
      { x = (of_string "9.8416"); y = (of_string "4.2192"); z = (of_string "-6.4581") }, (* C2   *)
      { x = (of_string "7.9885"); y = (of_string "5.0632"); z = (of_string "-5.6446") }, (* C4   *)
      { x = (of_string "7.6822"); y = (of_string "5.6856"); z = (of_string "-6.8194") }, (* C5   *)
      { x = (of_string "8.5831"); y = (of_string "5.5215"); z = (of_string "-7.8840") }, (* C6 *)
      (G (
      { x = (of_string "10.9733"); y = (of_string "3.5117"); z = (of_string "-6.4286") }, (* N2   *)
      { x = (of_string "6.4857"); y = (of_string "6.3816"); z = (of_string "-6.7035") }, (* N7   *)
      { x = (of_string "6.9740"); y = (of_string "5.3703"); z = (of_string "-4.7760") }, (* N9   *)
      { x = (of_string "6.1133"); y = (of_string "6.1613"); z = (of_string "-5.4808") }, (* C8   *)
      { x = (of_string "8.4084"); y = (of_string "6.0747"); z = (of_string "-9.0933") }, (* O6   *)
      { x = (of_string "10.3759"); y = (of_string "4.5855"); z = (of_string "-8.3504") }, (* H1   *)
      { x = (of_string "11.6254"); y = (of_string "3.3761"); z = (of_string "-7.1879") }, (* H21  *)
      { x = (of_string "11.1917"); y = (of_string "3.0460"); z = (of_string "-5.5593") }, (* H22  *)
      { x = (of_string "5.1705"); y = (of_string "6.6830"); z = (of_string "-5.3167") }) (* H8   *)
      )
    )

let rG04
  = N(
      {    a= (of_string "-0.5426"); b= (of_string "-0.8175"); c=(of_string "0.1929"); (* dgf_base_tfo *)
           d=(of_string "0.8304"); e= (of_string "-0.5567"); f= (of_string "-0.0237");
           g=(of_string "0.1267"); h=(of_string "0.1473"); i=(of_string "0.9809");
           tx= (of_string "-0.5075"); ty=(of_string "8.3929"); tz=(of_string "0.2229") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "5.4352"); y = (of_string "8.2183"); z = (of_string "-2.7757") }, (* C5'  *)
      { x = (of_string "5.3830"); y = (of_string "8.7883"); z = (of_string "-1.8481") }, (* H5'  *)
      { x = (of_string "5.7729"); y = (of_string "8.7436"); z = (of_string "-3.6691") }, (* H5'' *)
      { x = (of_string "6.4830"); y = (of_string "7.1518"); z = (of_string "-2.5252") }, (* C4'  *)
      { x = (of_string "7.4749"); y = (of_string "7.5972"); z = (of_string "-2.4482") }, (* H4'  *)
      { x = (of_string "6.1626"); y = (of_string "6.4620"); z = (of_string "-1.2827") }, (* O4'  *)
      { x = (of_string "6.5431"); y = (of_string "5.0992"); z = (of_string "-1.3905") }, (* C1'  *)
      { x = (of_string "7.2871"); y = (of_string "4.9328"); z = (of_string "-0.6114") }, (* H1'  *)
      { x = (of_string "7.1852"); y = (of_string "4.8935"); z = (of_string "-2.7592") }, (* C2'  *)
      { x = (of_string "6.8573"); y = (of_string "3.9363"); z = (of_string "-3.1645") }, (* H2'' *)
      { x = (of_string "8.5780"); y = (of_string "5.1025"); z = (of_string "-2.6046") }, (* O2'  *)
      { x = (of_string "8.9516"); y = (of_string "4.7577"); z = (of_string "-1.7902") }, (* H2'  *)
      { x = (of_string "6.5522"); y = (of_string "6.0300"); z = (of_string "-3.5612") }, (* C3'  *)
      { x = (of_string "5.5420"); y = (of_string "5.7356"); z = (of_string "-3.8459") }, (* H3'  *)
      { x = (of_string "7.3487"); y = (of_string "6.4089"); z = (of_string "-4.6867") }, (* O3'  *)
      { x = (of_string "3.6343"); y = (of_string "2.6680"); z = (of_string "2.0783") }, (* N1   *)
      { x = (of_string "5.4505"); y = (of_string "3.9805"); z = (of_string "1.2446") }, (* N3   *)
      { x = (of_string "4.7540"); y = (of_string "3.3816"); z = (of_string "2.1851") }, (* C2   *)
      { x = (of_string "4.8805"); y = (of_string "3.7951"); z = (of_string "0.0354") }, (* C4   *)
      { x = (of_string "3.7416"); y = (of_string "3.0925"); z = (of_string "-0.2305") }, (* C5   *)
      { x = (of_string "3.0873"); y = (of_string "2.4980"); z = (of_string "0.8606") }, (* C6 *)
      (G (
      { x = (of_string "5.1433"); y = (of_string "3.4373"); z = (of_string "3.4609") }, (* N2   *)
      { x = (of_string "3.4605"); y = (of_string "3.1184"); z = (of_string "-1.5906") }, (* N7   *)
      { x = (of_string "5.3247"); y = (of_string "4.2695"); z = (of_string "-1.1710") }, (* N9   *)
      { x = (of_string "4.4244"); y = (of_string "3.8244"); z = (of_string "-2.0953") }, (* C8   *)
      { x = (of_string "1.9600"); y = (of_string "1.7805"); z = (of_string "0.7462") }, (* O6   *)
      { x = (of_string "3.2489"); y = (of_string "2.2879"); z = (of_string "2.9191") }, (* H1   *)
      { x = (of_string "4.6785"); y = (of_string "3.0243"); z = (of_string "4.2568") }, (* H21  *)
      { x = (of_string "5.9823"); y = (of_string "3.9654"); z = (of_string "3.6539") }, (* H22  *)
      { x = (of_string "4.2675"); y = (of_string "3.8876"); z = (of_string "-3.1721") }) (* H8   *)
      )
    )

let rG05
  = N(
      {    a= (of_string "-0.5891"); b=(of_string "0.0449"); c=(of_string "0.8068"); (* dgf_base_tfo *)
           d=(of_string "0.5375"); e=(of_string "0.7673"); f=(of_string "0.3498");
           g= (of_string "-0.6034"); h=(of_string "0.6397"); i= (of_string "-0.4762");
           tx= (of_string "-0.3019"); ty= (of_string "-3.7679"); tz= (of_string "-9.5913") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "4.5778"); y = (of_string "6.6594"); z = (of_string "-4.0364") }, (* C5'  *)
      { x = (of_string "4.9220"); y = (of_string "7.1963"); z = (of_string "-4.9204") }, (* H5'  *)
      { x = (of_string "3.7996"); y = (of_string "5.9091"); z = (of_string "-4.1764") }, (* H5'' *)
      { x = (of_string "5.7873"); y = (of_string "5.8869"); z = (of_string "-3.5482") }, (* C4'  *)
      { x = (of_string "6.0405"); y = (of_string "5.0875"); z = (of_string "-4.2446") }, (* H4'  *)
      { x = (of_string "6.9135"); y = (of_string "6.8036"); z = (of_string "-3.4310") }, (* O4'  *)
      { x = (of_string "7.7293"); y = (of_string "6.4084"); z = (of_string "-2.3392") }, (* C1'  *)
      { x = (of_string "8.7078"); y = (of_string "6.1815"); z = (of_string "-2.7624") }, (* H1'  *)
      { x = (of_string "7.1305"); y = (of_string "5.1418"); z = (of_string "-1.7347") }, (* C2'  *)
      { x = (of_string "7.2040"); y = (of_string "5.1982"); z = (of_string "-0.6486") }, (* H2'' *)
      { x = (of_string "7.7417"); y = (of_string "4.0392"); z = (of_string "-2.3813") }, (* O2'  *)
      { x = (of_string "8.6785"); y = (of_string "4.1443"); z = (of_string "-2.5630") }, (* H2'  *)
      { x = (of_string "5.6666"); y = (of_string "5.2728"); z = (of_string "-2.1536") }, (* C3'  *)
      { x = (of_string "5.1747"); y = (of_string "5.9805"); z = (of_string "-1.4863") }, (* H3'  *)
      { x = (of_string "4.9997"); y = (of_string "4.0086"); z = (of_string "-2.1973") }, (* O3'  *)
      { x = (of_string "10.2594"); y = (of_string "10.6774"); z = (of_string "-1.0056") }, (* N1   *)
      { x = (of_string "9.7528"); y = (of_string "8.7080"); z = (of_string "-2.2631") }, (* N3   *)
      { x = (of_string "10.4471"); y = (of_string "9.7876"); z = (of_string "-1.9791") }, (* C2   *)
      { x = (of_string "8.7271"); y = (of_string "8.5575"); z = (of_string "-1.3991") }, (* C4   *)
      { x = (of_string "8.4100"); y = (of_string "9.3803"); z = (of_string "-0.3580") }, (* C5   *)
      { x = (of_string "9.2294"); y = (of_string "10.5030"); z = (of_string "-0.1574") }, (* C6 *)
      (G (
      { x = (of_string "11.5110"); y = (of_string "10.1256"); z = (of_string "-2.7114") }, (* N2   *)
      { x = (of_string "7.2891"); y = (of_string "8.9068"); z = (of_string "0.3121") }, (* N7   *)
      { x = (of_string "7.7962"); y = (of_string "7.5519"); z = (of_string "-1.3859") }, (* N9   *)
      { x = (of_string "6.9702"); y = (of_string "7.8292"); z = (of_string "-0.3353") }, (* C8   *)
      { x = (of_string "9.0349"); y = (of_string "11.3951"); z = (of_string "0.8250") }, (* O6   *)
      { x = (of_string "10.9013"); y = (of_string "11.4422"); z = (of_string "-0.9512") }, (* H1   *)
      { x = (of_string "12.1031"); y = (of_string "10.9341"); z = (of_string "-2.5861") }, (* H21  *)
      { x = (of_string "11.7369"); y = (of_string "9.5180"); z = (of_string "-3.4859") }, (* H22  *)
      { x = (of_string "6.0888"); y = (of_string "7.3990"); z = (of_string "0.1403") }) (* H8   *)
      )
    )

let rG06
  = N(
      {    a= (of_string "-0.9815"); b=(of_string "0.0731"); c= (of_string "-0.1772"); (* dgf_base_tfo *)
           d=(of_string "0.1912"); e=(of_string "0.3054"); f= (of_string "-0.9328");
           g= (of_string "-0.0141"); h= (of_string "-0.9494"); i= (of_string "-0.3137");
           tx=(of_string "5.7506"); ty= (of_string "-5.1944"); tz=(of_string "4.7470") },
      {    a= (of_string "-0.8143"); b= (of_string "-0.5091"); c= (of_string "-0.2788"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0433"); e= (of_string "-0.4257"); f=(of_string "0.9038");
           g= (of_string "-0.5788"); h=(of_string "0.7480"); i=(of_string "0.3246");
           tx=(of_string "1.5227"); ty=(of_string "6.9114"); tz= (of_string "-7.0765") },
      {    a=(of_string "0.3822"); b= (of_string "-0.7477"); c=(of_string "0.5430"); (* P_O3'_180_tfo *)
           d=(of_string "0.4552"); e=(of_string "0.6637"); f=(of_string "0.5935");
           g= (of_string "-0.8042"); h=(of_string "0.0203"); i=(of_string "0.5941");
           tx= (of_string "-6.9472"); ty= (of_string "-4.1186"); tz= (of_string "-5.9108") },
      {    a=(of_string "0.5640"); b=(of_string "0.8007"); c= (of_string "-0.2022"); (* P_O3'_60_tfo *)
           d= (of_string "-0.8247"); e=(of_string "0.5587"); f= (of_string "-0.0878");
           g=(of_string "0.0426"); h=(of_string "0.2162"); i=(of_string "0.9754");
           tx=(of_string "6.2694"); ty= (of_string "-7.0540"); tz=(of_string "3.3316") },
      { x = (of_string "2.8930"); y = (of_string "8.5380"); z = (of_string "-3.3280") }, (* P    *)
      { x = (of_string "1.6980"); y = (of_string "7.6960"); z = (of_string "-3.5570") }, (* O1P  *)
      { x = (of_string "3.2260"); y = (of_string "9.5010"); z = (of_string "-4.4020") }, (* O2P  *)
      { x = (of_string "4.1590"); y = (of_string "7.6040"); z = (of_string "-3.0340") }, (* O5'  *)
      { x = (of_string "4.1214"); y = (of_string "6.7116"); z = (of_string "-1.9049") }, (* C5'  *)
      { x = (of_string "3.3465"); y = (of_string "5.9610"); z = (of_string "-2.0607") }, (* H5'  *)
      { x = (of_string "4.0789"); y = (of_string "7.2928"); z = (of_string "-0.9837") }, (* H5'' *)
      { x = (of_string "5.4170"); y = (of_string "5.9293"); z = (of_string "-1.8186") }, (* C4'  *)
      { x = (of_string "5.4506"); y = (of_string "5.3400"); z = (of_string "-0.9023") }, (* H4'  *)
      { x = (of_string "5.5067"); y = (of_string "5.0417"); z = (of_string "-2.9703") }, (* O4'  *)
      { x = (of_string "6.8650"); y = (of_string "4.9152"); z = (of_string "-3.3612") }, (* C1'  *)
      { x = (of_string "7.1090"); y = (of_string "3.8577"); z = (of_string "-3.2603") }, (* H1'  *)
      { x = (of_string "7.7152"); y = (of_string "5.7282"); z = (of_string "-2.3894") }, (* C2'  *)
      { x = (of_string "8.5029"); y = (of_string "6.2356"); z = (of_string "-2.9463") }, (* H2'' *)
      { x = (of_string "8.1036"); y = (of_string "4.8568"); z = (of_string "-1.3419") }, (* O2'  *)
      { x = (of_string "8.3270"); y = (of_string "3.9651"); z = (of_string "-1.6184") }, (* H2'  *)
      { x = (of_string "6.7003"); y = (of_string "6.7565"); z = (of_string "-1.8911") }, (* C3'  *)
      { x = (of_string "6.5898"); y = (of_string "7.5329"); z = (of_string "-2.6482") }, (* H3'  *)
      { x = (of_string "7.0505"); y = (of_string "7.2878"); z = (of_string "-0.6105") }, (* O3'  *)
      { x = (of_string "6.6624"); y = (of_string "3.5061"); z = (of_string "-8.2986") }, (* N1   *)
      { x = (of_string "6.5810"); y = (of_string "3.2570"); z = (of_string "-5.9221") }, (* N3   *)
      { x = (of_string "6.5151"); y = (of_string "2.8263"); z = (of_string "-7.1625") }, (* C2   *)
      { x = (of_string "6.8364"); y = (of_string "4.5817"); z = (of_string "-5.8882") }, (* C4   *)
      { x = (of_string "7.0116"); y = (of_string "5.4064"); z = (of_string "-6.9609") }, (* C5   *)
      { x = (of_string "6.9173"); y = (of_string "4.8260"); z = (of_string "-8.2361") }, (* C6 *)
      (G (
      { x = (of_string "6.2717"); y = (of_string "1.5402"); z = (of_string "-7.4250") }, (* N2   *)
      { x = (of_string "7.2573"); y = (of_string "6.7070"); z = (of_string "-6.5394") }, (* N7   *)
      { x = (of_string "6.9740"); y = (of_string "5.3703"); z = (of_string "-4.7760") }, (* N9   *)
      { x = (of_string "7.2238"); y = (of_string "6.6275"); z = (of_string "-5.2453") }, (* C8   *)
      { x = (of_string "7.0668"); y = (of_string "5.5163"); z = (of_string "-9.3763") }, (* O6   *)
      { x = (of_string "6.5754"); y = (of_string "2.9964"); z = (of_string "-9.1545") }, (* H1   *)
      { x = (of_string "6.1908"); y = (of_string "1.1105"); z = (of_string "-8.3354") }, (* H21  *)
      { x = (of_string "6.1346"); y = (of_string "0.9352"); z = (of_string "-6.6280") }, (* H22  *)
      { x = (of_string "7.4108"); y = (of_string "7.6227"); z = (of_string "-4.8418") }) (* H8   *)
      )
    )

let rG07
  = N(
      {    a=(of_string "0.0894"); b= (of_string "-0.6059"); c=(of_string "0.7905"); (* dgf_base_tfo *)
           d= (of_string "-0.6810"); e=(of_string "0.5420"); f=(of_string "0.4924");
           g= (of_string "-0.7268"); h= (of_string "-0.5824"); i= (of_string "-0.3642");
           tx=(of_string "34.1424"); ty=(of_string "45.9610"); tz= (of_string "-11.8600") },
      {    a= (of_string "-0.8644"); b= (of_string "-0.4956"); c= (of_string "-0.0851"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0427"); e=(of_string "0.2409"); f= (of_string "-0.9696");
           g=(of_string "0.5010"); h= (of_string "-0.8345"); i= (of_string "-0.2294");
           tx=(of_string "4.0167"); ty=(of_string "54.5377"); tz=(of_string "12.4779") },
      {    a=(of_string "0.3706"); b= (of_string "-0.6167"); c=(of_string "0.6945"); (* P_O3'_180_tfo *)
           d= (of_string "-0.2867"); e= (of_string "-0.7872"); f= (of_string "-0.5460");
           g=(of_string "0.8834"); h=(of_string "0.0032"); i= (of_string "-0.4686");
           tx= (of_string "-52.9020"); ty=(of_string "18.6313"); tz= (of_string "-0.6709") },
      {    a=(of_string "0.4155"); b=(of_string "0.9025"); c= (of_string "-0.1137"); (* P_O3'_60_tfo *)
           d=(of_string "0.9040"); e= (of_string "-0.4236"); f= (of_string "-0.0582");
           g= (of_string "-0.1007"); h= (of_string "-0.0786"); i= (of_string "-0.9918");
           tx= (of_string "-7.6624"); ty= (of_string "-25.2080"); tz=(of_string "49.5181") },
      { x = (of_string "31.3810"); y = (of_string "0.1400"); z = (of_string "47.5810") }, (* P    *)
      { x = (of_string "29.9860"); y = (of_string "0.6630"); z = (of_string "47.6290") }, (* O1P  *)
      { x = (of_string "31.7210"); y = (of_string "-0.6460"); z = (of_string "48.8090") }, (* O2P  *)
      { x = (of_string "32.4940"); y = (of_string "1.2540"); z = (of_string "47.2740") }, (* O5'  *)
      { x = (of_string "33.8709"); y = (of_string "0.7918"); z = (of_string "47.2113") }, (* C5'  *)
      { x = (of_string "34.1386"); y = (of_string "0.5870"); z = (of_string "46.1747") }, (* H5'  *)
      { x = (of_string "34.0186"); y = (of_string "-0.0095"); z = (of_string "47.9353") }, (* H5'' *)
      { x = (of_string "34.7297"); y = (of_string "1.9687"); z = (of_string "47.6685") }, (* C4'  *)
      { x = (of_string "35.7723"); y = (of_string "1.6845"); z = (of_string "47.8113") }, (* H4'  *)
      { x = (of_string "34.6455"); y = (of_string "2.9768"); z = (of_string "46.6660") }, (* O4'  *)
      { x = (of_string "34.1690"); y = (of_string "4.1829"); z = (of_string "47.2627") }, (* C1'  *)
      { x = (of_string "35.0437"); y = (of_string "4.7633"); z = (of_string "47.5560") }, (* H1'  *)
      { x = (of_string "33.4145"); y = (of_string "3.7532"); z = (of_string "48.4954") }, (* C2'  *)
      { x = (of_string "32.4340"); y = (of_string "3.3797"); z = (of_string "48.2001") }, (* H2'' *)
      { x = (of_string "33.3209"); y = (of_string "4.6953"); z = (of_string "49.5217") }, (* O2'  *)
      { x = (of_string "33.2374"); y = (of_string "5.6059"); z = (of_string "49.2295") }, (* H2'  *)
      { x = (of_string "34.2724"); y = (of_string "2.5970"); z = (of_string "48.9773") }, (* C3'  *)
      { x = (of_string "33.6373"); y = (of_string "1.8935"); z = (of_string "49.5157") }, (* H3'  *)
      { x = (of_string "35.3453"); y = (of_string "3.1884"); z = (of_string "49.7285") }, (* O3'  *)
      { x = (of_string "34.0511"); y = (of_string "7.8930"); z = (of_string "43.7791") }, (* N1   *)
      { x = (of_string "34.9937"); y = (of_string "6.3369"); z = (of_string "45.3199") }, (* N3   *)
      { x = (of_string "35.0882"); y = (of_string "7.3126"); z = (of_string "44.4200") }, (* C2   *)
      { x = (of_string "33.7190"); y = (of_string "5.9650"); z = (of_string "45.5374") }, (* C4   *)
      { x = (of_string "32.5845"); y = (of_string "6.4770"); z = (of_string "44.9458") }, (* C5   *)
      { x = (of_string "32.7430"); y = (of_string "7.5179"); z = (of_string "43.9914") }, (* C6 *)
      (G (
      { x = (of_string "36.3030"); y = (of_string "7.7827"); z = (of_string "44.1036") }, (* N2   *)
      { x = (of_string "31.4499"); y = (of_string "5.8335"); z = (of_string "45.4368") }, (* N7   *)
      { x = (of_string "33.2760"); y = (of_string "4.9817"); z = (of_string "46.4043") }, (* N9   *)
      { x = (of_string "31.9235"); y = (of_string "4.9639"); z = (of_string "46.2934") }, (* C8   *)
      { x = (of_string "31.8602"); y = (of_string "8.1000"); z = (of_string "43.3695") }, (* O6   *)
      { x = (of_string "34.2623"); y = (of_string "8.6223"); z = (of_string "43.1283") }, (* H1   *)
      { x = (of_string "36.5188"); y = (of_string "8.5081"); z = (of_string "43.4347") }, (* H21  *)
      { x = (of_string "37.0888"); y = (of_string "7.3524"); z = (of_string "44.5699") }, (* H22  *)
      { x = (of_string "31.0815"); y = (of_string "4.4201"); z = (of_string "46.7218") }) (* H8   *)
      )
    )

let rG08
  = N(
      {    a=(of_string "0.2224"); b=(of_string "0.6335"); c=(of_string "0.7411"); (* dgf_base_tfo *)
           d= (of_string "-0.3644"); e= (of_string "-0.6510"); f=(of_string "0.6659");
           g=(of_string "0.9043"); h= (of_string "-0.4181"); i=(of_string "0.0861");
           tx= (of_string "-47.6824"); ty= (of_string "-0.5823"); tz= (of_string "-31.7554") },
      {    a= (of_string "-0.8644"); b= (of_string "-0.4956"); c= (of_string "-0.0851"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0427"); e=(of_string "0.2409"); f= (of_string "-0.9696");
           g=(of_string "0.5010"); h= (of_string "-0.8345"); i= (of_string "-0.2294");
           tx=(of_string "4.0167"); ty=(of_string "54.5377"); tz=(of_string "12.4779") },
      {    a=(of_string "0.3706"); b= (of_string "-0.6167"); c=(of_string "0.6945"); (* P_O3'_180_tfo *)
           d= (of_string "-0.2867"); e= (of_string "-0.7872"); f= (of_string "-0.5460");
           g=(of_string "0.8834"); h=(of_string "0.0032"); i= (of_string "-0.4686");
           tx= (of_string "-52.9020"); ty=(of_string "18.6313"); tz= (of_string "-0.6709") },
      {    a=(of_string "0.4155"); b=(of_string "0.9025"); c= (of_string "-0.1137"); (* P_O3'_60_tfo *)
           d=(of_string "0.9040"); e= (of_string "-0.4236"); f= (of_string "-0.0582");
           g= (of_string "-0.1007"); h= (of_string "-0.0786"); i= (of_string "-0.9918");
           tx= (of_string "-7.6624"); ty= (of_string "-25.2080"); tz=(of_string "49.5181") },
      { x = (of_string "31.3810"); y = (of_string "0.1400"); z = (of_string "47.5810") }, (* P    *)
      { x = (of_string "29.9860"); y = (of_string "0.6630"); z = (of_string "47.6290") }, (* O1P  *)
      { x = (of_string "31.7210"); y = (of_string "-0.6460"); z = (of_string "48.8090") }, (* O2P  *)
      { x = (of_string "32.4940"); y = (of_string "1.2540"); z = (of_string "47.2740") }, (* O5'  *)
      { x = (of_string "32.5924"); y = (of_string "2.3488"); z = (of_string "48.2255") }, (* C5'  *)
      { x = (of_string "33.3674"); y = (of_string "2.1246"); z = (of_string "48.9584") }, (* H5'  *)
      { x = (of_string "31.5994"); y = (of_string "2.5917"); z = (of_string "48.6037") }, (* H5'' *)
      { x = (of_string "33.0722"); y = (of_string "3.5577"); z = (of_string "47.4258") }, (* C4'  *)
      { x = (of_string "33.0310"); y = (of_string "4.4778"); z = (of_string "48.0089") }, (* H4'  *)
      { x = (of_string "34.4173"); y = (of_string "3.3055"); z = (of_string "47.0316") }, (* O4'  *)
      { x = (of_string "34.5056"); y = (of_string "3.3910"); z = (of_string "45.6094") }, (* C1'  *)
      { x = (of_string "34.7881"); y = (of_string "4.4152"); z = (of_string "45.3663") }, (* H1'  *)
      { x = (of_string "33.1122"); y = (of_string "3.1198"); z = (of_string "45.1010") }, (* C2'  *)
      { x = (of_string "32.9230"); y = (of_string "2.0469"); z = (of_string "45.1369") }, (* H2'' *)
      { x = (of_string "32.7946"); y = (of_string "3.6590"); z = (of_string "43.8529") }, (* O2'  *)
      { x = (of_string "33.5170"); y = (of_string "3.6707"); z = (of_string "43.2207") }, (* H2'  *)
      { x = (of_string "32.2730"); y = (of_string "3.8173"); z = (of_string "46.1566") }, (* C3'  *)
      { x = (of_string "31.3094"); y = (of_string "3.3123"); z = (of_string "46.2244") }, (* H3'  *)
      { x = (of_string "32.2391"); y = (of_string "5.2039"); z = (of_string "45.7807") }, (* O3'  *)
      { x = (of_string "39.3337"); y = (of_string "2.7157"); z = (of_string "44.1441") }, (* N1   *)
      { x = (of_string "37.4430"); y = (of_string "3.8242"); z = (of_string "45.0824") }, (* N3   *)
      { x = (of_string "38.7276"); y = (of_string "3.7646"); z = (of_string "44.7403") }, (* C2   *)
      { x = (of_string "36.7791"); y = (of_string "2.6963"); z = (of_string "44.7704") }, (* C4   *)
      { x = (of_string "37.2860"); y = (of_string "1.5653"); z = (of_string "44.1678") }, (* C5   *)
      { x = (of_string "38.6647"); y = (of_string "1.5552"); z = (of_string "43.8235") }, (* C6 *)
      (G (
      { x = (of_string "39.5123"); y = (of_string "4.8216"); z = (of_string "44.9936") }, (* N2   *)
      { x = (of_string "36.2829"); y = (of_string "0.6110"); z = (of_string "44.0078") }, (* N7   *)
      { x = (of_string "35.4394"); y = (of_string "2.4314"); z = (of_string "44.9931") }, (* N9   *)
      { x = (of_string "35.2180"); y = (of_string "1.1815"); z = (of_string "44.5128") }, (* C8   *)
      { x = (of_string "39.2907"); y = (of_string "0.6514"); z = (of_string "43.2796") }, (* O6   *)
      { x = (of_string "40.3076"); y = (of_string "2.8048"); z = (of_string "43.9352") }, (* H1   *)
      { x = (of_string "40.4994"); y = (of_string "4.9066"); z = (of_string "44.7977") }, (* H21  *)
      { x = (of_string "39.0738"); y = (of_string "5.6108"); z = (of_string "45.4464") }, (* H22  *)
      { x = (of_string "34.3856"); y = (of_string "0.4842"); z = (of_string "44.4185") }) (* H8   *)
      )
    )

let rG09
  = N(
      {    a= (of_string "-0.9699"); b= (of_string "-0.1688"); c= (of_string "-0.1753"); (* dgf_base_tfo *)
           d= (of_string "-0.1050"); e= (of_string "-0.3598"); f=(of_string "0.9271");
           g= (of_string "-0.2196"); h=(of_string "0.9176"); i=(of_string "0.3312");
           tx=(of_string "45.6217"); ty= (of_string "-38.9484"); tz= (of_string "-12.3208") },
      {    a= (of_string "-0.8644"); b= (of_string "-0.4956"); c= (of_string "-0.0851"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0427"); e=(of_string "0.2409"); f= (of_string "-0.9696");
           g=(of_string "0.5010"); h= (of_string "-0.8345"); i= (of_string "-0.2294");
           tx=(of_string "4.0167"); ty=(of_string "54.5377"); tz=(of_string "12.4779") },
      {    a=(of_string "0.3706"); b= (of_string "-0.6167"); c=(of_string "0.6945"); (* P_O3'_180_tfo *)
           d= (of_string "-0.2867"); e= (of_string "-0.7872"); f= (of_string "-0.5460");
           g=(of_string "0.8834"); h=(of_string "0.0032"); i= (of_string "-0.4686");
           tx= (of_string "-52.9020"); ty=(of_string "18.6313"); tz= (of_string "-0.6709") },
      {    a=(of_string "0.4155"); b=(of_string "0.9025"); c= (of_string "-0.1137"); (* P_O3'_60_tfo *)
           d=(of_string "0.9040"); e= (of_string "-0.4236"); f= (of_string "-0.0582");
           g= (of_string "-0.1007"); h= (of_string "-0.0786"); i= (of_string "-0.9918");
           tx= (of_string "-7.6624"); ty= (of_string "-25.2080"); tz=(of_string "49.5181") },
      { x = (of_string "31.3810"); y = (of_string "0.1400"); z = (of_string "47.5810") }, (* P    *)
      { x = (of_string "29.9860"); y = (of_string "0.6630"); z = (of_string "47.6290") }, (* O1P  *)
      { x = (of_string "31.7210"); y = (of_string "-0.6460"); z = (of_string "48.8090") }, (* O2P  *)
      { x = (of_string "32.4940"); y = (of_string "1.2540"); z = (of_string "47.2740") }, (* O5'  *)
      { x = (of_string "33.8709"); y = (of_string "0.7918"); z = (of_string "47.2113") }, (* C5'  *)
      { x = (of_string "34.1386"); y = (of_string "0.5870"); z = (of_string "46.1747") }, (* H5'  *)
      { x = (of_string "34.0186"); y = (of_string "-0.0095"); z = (of_string "47.9353") }, (* H5'' *)
      { x = (of_string "34.7297"); y = (of_string "1.9687"); z = (of_string "47.6685") }, (* C4'  *)
      { x = (of_string "34.5880"); y = (of_string "2.8482"); z = (of_string "47.0404") }, (* H4'  *)
      { x = (of_string "34.3575"); y = (of_string "2.2770"); z = (of_string "49.0081") }, (* O4'  *)
      { x = (of_string "35.5157"); y = (of_string "2.1993"); z = (of_string "49.8389") }, (* C1'  *)
      { x = (of_string "35.9424"); y = (of_string "3.2010"); z = (of_string "49.8893") }, (* H1'  *)
      { x = (of_string "36.4701"); y = (of_string "1.2820"); z = (of_string "49.1169") }, (* C2'  *)
      { x = (of_string "36.1545"); y = (of_string "0.2498"); z = (of_string "49.2683") }, (* H2'' *)
      { x = (of_string "37.8262"); y = (of_string "1.4547"); z = (of_string "49.4008") }, (* O2'  *)
      { x = (of_string "38.0227"); y = (of_string "1.6945"); z = (of_string "50.3094") }, (* H2'  *)
      { x = (of_string "36.2242"); y = (of_string "1.6797"); z = (of_string "47.6725") }, (* C3'  *)
      { x = (of_string "36.4297"); y = (of_string "0.8197"); z = (of_string "47.0351") }, (* H3'  *)
      { x = (of_string "37.0289"); y = (of_string "2.8480"); z = (of_string "47.4426") }, (* O3'  *)
      { x = (of_string "34.3005"); y = (of_string "3.5042"); z = (of_string "54.6070") }, (* N1   *)
      { x = (of_string "34.7693"); y = (of_string "3.7936"); z = (of_string "52.2874") }, (* N3   *)
      { x = (of_string "34.4484"); y = (of_string "4.2541"); z = (of_string "53.4939") }, (* C2   *)
      { x = (of_string "34.9354"); y = (of_string "2.4584"); z = (of_string "52.2785") }, (* C4   *)
      { x = (of_string "34.8092"); y = (of_string "1.5915"); z = (of_string "53.3422") }, (* C5   *)
      { x = (of_string "34.4646"); y = (of_string "2.1367"); z = (of_string "54.6085") }, (* C6 *)
      (G (
      { x = (of_string "34.2514"); y = (of_string "5.5708"); z = (of_string "53.6503") }, (* N2   *)
      { x = (of_string "35.0641"); y = (of_string "0.2835"); z = (of_string "52.9337") }, (* N7   *)
      { x = (of_string "35.2669"); y = (of_string "1.6690"); z = (of_string "51.1915") }, (* N9   *)
      { x = (of_string "35.3288"); y = (of_string "0.3954"); z = (of_string "51.6563") }, (* C8   *)
      { x = (of_string "34.3151"); y = (of_string "1.5317"); z = (of_string "55.6650") }, (* O6   *)
      { x = (of_string "34.0623"); y = (of_string "3.9797"); z = (of_string "55.4539") }, (* H1   *)
      { x = (of_string "33.9950"); y = (of_string "6.0502"); z = (of_string "54.5016") }, (* H21  *)
      { x = (of_string "34.3512"); y = (of_string "6.1432"); z = (of_string "52.8242") }, (* H22  *)
      { x = (of_string "35.5414"); y = (of_string "-0.6006"); z = (of_string "51.2679") }) (* H8   *)
      )
    )

let rG10
  = N(
      {    a= (of_string "-0.0980"); b= (of_string "-0.9723"); c=(of_string "0.2122"); (* dgf_base_tfo *)
           d= (of_string "-0.9731"); e=(of_string "0.1383"); f=(of_string "0.1841");
           g= (of_string "-0.2083"); h= (of_string "-0.1885"); i= (of_string "-0.9597");
           tx=(of_string "17.8469"); ty=(of_string "38.8265"); tz=(of_string "37.0475") },
      {    a= (of_string "-0.8644"); b= (of_string "-0.4956"); c= (of_string "-0.0851"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0427"); e=(of_string "0.2409"); f= (of_string "-0.9696");
           g=(of_string "0.5010"); h= (of_string "-0.8345"); i= (of_string "-0.2294");
           tx=(of_string "4.0167"); ty=(of_string "54.5377"); tz=(of_string "12.4779") },
      {    a=(of_string "0.3706"); b= (of_string "-0.6167"); c=(of_string "0.6945"); (* P_O3'_180_tfo *)
           d= (of_string "-0.2867"); e= (of_string "-0.7872"); f= (of_string "-0.5460");
           g=(of_string "0.8834"); h=(of_string "0.0032"); i= (of_string "-0.4686");
           tx= (of_string "-52.9020"); ty=(of_string "18.6313"); tz= (of_string "-0.6709") },
      {    a=(of_string "0.4155"); b=(of_string "0.9025"); c= (of_string "-0.1137"); (* P_O3'_60_tfo *)
           d=(of_string "0.9040"); e= (of_string "-0.4236"); f= (of_string "-0.0582");
           g= (of_string "-0.1007"); h= (of_string "-0.0786"); i= (of_string "-0.9918");
           tx= (of_string "-7.6624"); ty= (of_string "-25.2080"); tz=(of_string "49.5181") },
      { x = (of_string "31.3810"); y = (of_string "0.1400"); z = (of_string "47.5810") }, (* P    *)
      { x = (of_string "29.9860"); y = (of_string "0.6630"); z = (of_string "47.6290") }, (* O1P  *)
      { x = (of_string "31.7210"); y = (of_string "-0.6460"); z = (of_string "48.8090") }, (* O2P  *)
      { x = (of_string "32.4940"); y = (of_string "1.2540"); z = (of_string "47.2740") }, (* O5'  *)
      { x = (of_string "32.5924"); y = (of_string "2.3488"); z = (of_string "48.2255") }, (* C5'  *)
      { x = (of_string "33.3674"); y = (of_string "2.1246"); z = (of_string "48.9584") }, (* H5'  *)
      { x = (of_string "31.5994"); y = (of_string "2.5917"); z = (of_string "48.6037") }, (* H5'' *)
      { x = (of_string "33.0722"); y = (of_string "3.5577"); z = (of_string "47.4258") }, (* C4'  *)
      { x = (of_string "34.0333"); y = (of_string "3.3761"); z = (of_string "46.9447") }, (* H4'  *)
      { x = (of_string "32.0890"); y = (of_string "3.8338"); z = (of_string "46.4332") }, (* O4'  *)
      { x = (of_string "31.6377"); y = (of_string "5.1787"); z = (of_string "46.5914") }, (* C1'  *)
      { x = (of_string "32.2499"); y = (of_string "5.8016"); z = (of_string "45.9392") }, (* H1'  *)
      { x = (of_string "31.9167"); y = (of_string "5.5319"); z = (of_string "48.0305") }, (* C2'  *)
      { x = (of_string "31.1507"); y = (of_string "5.0820"); z = (of_string "48.6621") }, (* H2'' *)
      { x = (of_string "32.0865"); y = (of_string "6.8890"); z = (of_string "48.3114") }, (* O2'  *)
      { x = (of_string "31.5363"); y = (of_string "7.4819"); z = (of_string "47.7942") }, (* H2'  *)
      { x = (of_string "33.2398"); y = (of_string "4.8224"); z = (of_string "48.2563") }, (* C3'  *)
      { x = (of_string "33.3166"); y = (of_string "4.5570"); z = (of_string "49.3108") }, (* H3'  *)
      { x = (of_string "34.2528"); y = (of_string "5.7056"); z = (of_string "47.7476") }, (* O3'  *)
      { x = (of_string "28.2782"); y = (of_string "6.3049"); z = (of_string "42.9364") }, (* N1   *)
      { x = (of_string "30.4001"); y = (of_string "5.8547"); z = (of_string "43.9258") }, (* N3   *)
      { x = (of_string "29.6195"); y = (of_string "6.1568"); z = (of_string "42.8913") }, (* C2   *)
      { x = (of_string "29.7005"); y = (of_string "5.7006"); z = (of_string "45.0649") }, (* C4   *)
      { x = (of_string "28.3383"); y = (of_string "5.8221"); z = (of_string "45.2343") }, (* C5   *)
      { x = (of_string "27.5519"); y = (of_string "6.1461"); z = (of_string "44.0958") }, (* C6 *)
      (G (
      { x = (of_string "30.1838"); y = (of_string "6.3385"); z = (of_string "41.6890") }, (* N2   *)
      { x = (of_string "27.9936"); y = (of_string "5.5926"); z = (of_string "46.5651") }, (* N7   *)
      { x = (of_string "30.2046"); y = (of_string "5.3825"); z = (of_string "46.3136") }, (* N9   *)
      { x = (of_string "29.1371"); y = (of_string "5.3398"); z = (of_string "47.1506") }, (* C8   *)
      { x = (of_string "26.3361"); y = (of_string "6.3024"); z = (of_string "44.0495") }, (* O6   *)
      { x = (of_string "27.8122"); y = (of_string "6.5394"); z = (of_string "42.0833") }, (* H1   *)
      { x = (of_string "29.7125"); y = (of_string "6.5595"); z = (of_string "40.8235") }, (* H21  *)
      { x = (of_string "31.1859"); y = (of_string "6.2231"); z = (of_string "41.6389") }, (* H22  *)
      { x = (of_string "28.9406"); y = (of_string "5.1504"); z = (of_string "48.2059") }) (* H8   *)
      )
    )

let rGs = [rG01;rG02;rG03;rG04;rG05;rG06;rG07;rG08;rG09;rG10]

let rU
  = N(
      {    a= (of_string "-0.0359"); b= (of_string "-0.8071"); c=(of_string "0.5894"); (* dgf_base_tfo *)
           d= (of_string "-0.2669"); e=(of_string "0.5761"); f=(of_string "0.7726");
           g= (of_string "-0.9631"); h= (of_string "-0.1296"); i= (of_string "-0.2361");
           tx=(of_string "0.1584"); ty=(of_string "8.3434"); tz=(of_string "0.5434") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "5.2430"); y = (of_string "-8.2420"); z = (of_string "2.8260") }, (* C5'  *)
      { x = (of_string "5.1974"); y = (of_string "-8.8497"); z = (of_string "1.9223") }, (* H5'  *)
      { x = (of_string "5.5548"); y = (of_string "-8.7348"); z = (of_string "3.7469") }, (* H5'' *)
      { x = (of_string "6.3140"); y = (of_string "-7.2060"); z = (of_string "2.5510") }, (* C4'  *)
      { x = (of_string "7.2954"); y = (of_string "-7.6762"); z = (of_string "2.4898") }, (* H4'  *)
      { x = (of_string "6.0140"); y = (of_string "-6.5420"); z = (of_string "1.2890") }, (* O4'  *)
      { x = (of_string "6.4190"); y = (of_string "-5.1840"); z = (of_string "1.3620") }, (* C1'  *)
      { x = (of_string "7.1608"); y = (of_string "-5.0495"); z = (of_string "0.5747") }, (* H1'  *)
      { x = (of_string "7.0760"); y = (of_string "-4.9560"); z = (of_string "2.7270") }, (* C2'  *)
      { x = (of_string "6.7770"); y = (of_string "-3.9803"); z = (of_string "3.1099") }, (* H2'' *)
      { x = (of_string "8.4500"); y = (of_string "-5.1930"); z = (of_string "2.5810") }, (* O2'  *)
      { x = (of_string "8.8309"); y = (of_string "-4.8755"); z = (of_string "1.7590") }, (* H2'  *)
      { x = (of_string "6.4060"); y = (of_string "-6.0590"); z = (of_string "3.5580") }, (* C3'  *)
      { x = (of_string "5.4021"); y = (of_string "-5.7313"); z = (of_string "3.8281") }, (* H3'  *)
      { x = (of_string "7.1570"); y = (of_string "-6.4240"); z = (of_string "4.7070") }, (* O3'  *)
      { x = (of_string "5.2170"); y = (of_string "-4.3260"); z = (of_string "1.1690") }, (* N1   *)
      { x = (of_string "4.2960"); y = (of_string "-2.2560"); z = (of_string "0.6290") }, (* N3   *)
      { x = (of_string "5.4330"); y = (of_string "-3.0200"); z = (of_string "0.7990") }, (* C2   *)
      { x = (of_string "2.9930"); y = (of_string "-2.6780"); z = (of_string "0.7940") }, (* C4   *)
      { x = (of_string "2.8670"); y = (of_string "-4.0630"); z = (of_string "1.1830") }, (* C5   *)
      { x = (of_string "3.9570"); y = (of_string "-4.8300"); z = (of_string "1.3550") }, (* C6 *)
      (U (
      { x = (of_string "6.5470"); y = (of_string "-2.5560"); z = (of_string "0.6290") }, (* O2   *)
      { x = (of_string "2.0540"); y = (of_string "-1.9000"); z = (of_string "0.6130") }, (* O4   *)
      { x = (of_string "4.4300"); y = (of_string "-1.3020"); z = (of_string "0.3600") }, (* H3   *)
      { x = (of_string "1.9590"); y = (of_string "-4.4570"); z = (of_string "1.3250") }, (* H5   *)
      { x = (of_string "3.8460"); y = (of_string "-5.7860"); z = (of_string "1.6240") }) (* H6   *)
      )
    )

let rU01
  = N(
      {    a= (of_string "-0.0137"); b= (of_string "-0.8012"); c=(of_string "0.5983"); (* dgf_base_tfo *)
           d= (of_string "-0.2523"); e=(of_string "0.5817"); f=(of_string "0.7733");
           g= (of_string "-0.9675"); h= (of_string "-0.1404"); i= (of_string "-0.2101");
           tx=(of_string "0.2031"); ty=(of_string "8.3874"); tz=(of_string "0.4228") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "5.2416"); y = (of_string "-8.2422"); z = (of_string "2.8181") }, (* C5'  *)
      { x = (of_string "5.2050"); y = (of_string "-8.8128"); z = (of_string "1.8901") }, (* H5'  *)
      { x = (of_string "5.5368"); y = (of_string "-8.7738"); z = (of_string "3.7227") }, (* H5'' *)
      { x = (of_string "6.3232"); y = (of_string "-7.2037"); z = (of_string "2.6002") }, (* C4'  *)
      { x = (of_string "7.3048"); y = (of_string "-7.6757"); z = (of_string "2.5577") }, (* H4'  *)
      { x = (of_string "6.0635"); y = (of_string "-6.5092"); z = (of_string "1.3456") }, (* O4'  *)
      { x = (of_string "6.4697"); y = (of_string "-5.1547"); z = (of_string "1.4629") }, (* C1'  *)
      { x = (of_string "7.2354"); y = (of_string "-5.0043"); z = (of_string "0.7018") }, (* H1'  *)
      { x = (of_string "7.0856"); y = (of_string "-4.9610"); z = (of_string "2.8521") }, (* C2'  *)
      { x = (of_string "6.7777"); y = (of_string "-3.9935"); z = (of_string "3.2487") }, (* H2'' *)
      { x = (of_string "8.4627"); y = (of_string "-5.1992"); z = (of_string "2.7423") }, (* O2'  *)
      { x = (of_string "8.8693"); y = (of_string "-4.8638"); z = (of_string "1.9399") }, (* H2'  *)
      { x = (of_string "6.3877"); y = (of_string "-6.0809"); z = (of_string "3.6362") }, (* C3'  *)
      { x = (of_string "5.3770"); y = (of_string "-5.7562"); z = (of_string "3.8834") }, (* H3'  *)
      { x = (of_string "7.1024"); y = (of_string "-6.4754"); z = (of_string "4.7985") }, (* O3'  *)
      { x = (of_string "5.2764"); y = (of_string "-4.2883"); z = (of_string "1.2538") }, (* N1   *)
      { x = (of_string "4.3777"); y = (of_string "-2.2062"); z = (of_string "0.7229") }, (* N3   *)
      { x = (of_string "5.5069"); y = (of_string "-2.9779"); z = (of_string "0.9088") }, (* C2   *)
      { x = (of_string "3.0693"); y = (of_string "-2.6246"); z = (of_string "0.8500") }, (* C4   *)
      { x = (of_string "2.9279"); y = (of_string "-4.0146"); z = (of_string "1.2149") }, (* C5   *)
      { x = (of_string "4.0101"); y = (of_string "-4.7892"); z = (of_string "1.4017") }, (* C6 *)
      (U (
      { x = (of_string "6.6267"); y = (of_string "-2.5166"); z = (of_string "0.7728") }, (* O2   *)
      { x = (of_string "2.1383"); y = (of_string "-1.8396"); z = (of_string "0.6581") }, (* O4   *)
      { x = (of_string "4.5223"); y = (of_string "-1.2489"); z = (of_string "0.4716") }, (* H3   *)
      { x = (of_string "2.0151"); y = (of_string "-4.4065"); z = (of_string "1.3290") }, (* H5   *)
      { x = (of_string "3.8886"); y = (of_string "-5.7486"); z = (of_string "1.6535") }) (* H6   *)
      )
    )

let rU02
  = N(
      {    a=(of_string "0.5141"); b=(of_string "0.0246"); c=(of_string "0.8574"); (* dgf_base_tfo *)
           d= (of_string "-0.5547"); e= (of_string "-0.7529"); f=(of_string "0.3542");
           g=(of_string "0.6542"); h= (of_string "-0.6577"); i= (of_string "-0.3734");
           tx= (of_string "-9.1111"); ty= (of_string "-3.4598"); tz= (of_string "-3.2939") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "4.3825"); y = (of_string "-6.6585"); z = (of_string "4.0489") }, (* C5'  *)
      { x = (of_string "4.6841"); y = (of_string "-7.2019"); z = (of_string "4.9443") }, (* H5'  *)
      { x = (of_string "3.6189"); y = (of_string "-5.8889"); z = (of_string "4.1625") }, (* H5'' *)
      { x = (of_string "5.6255"); y = (of_string "-5.9175"); z = (of_string "3.5998") }, (* C4'  *)
      { x = (of_string "5.8732"); y = (of_string "-5.1228"); z = (of_string "4.3034") }, (* H4'  *)
      { x = (of_string "6.7337"); y = (of_string "-6.8605"); z = (of_string "3.5222") }, (* O4'  *)
      { x = (of_string "7.5932"); y = (of_string "-6.4923"); z = (of_string "2.4548") }, (* C1'  *)
      { x = (of_string "8.5661"); y = (of_string "-6.2983"); z = (of_string "2.9064") }, (* H1'  *)
      { x = (of_string "7.0527"); y = (of_string "-5.2012"); z = (of_string "1.8322") }, (* C2'  *)
      { x = (of_string "7.1627"); y = (of_string "-5.2525"); z = (of_string "0.7490") }, (* H2'' *)
      { x = (of_string "7.6666"); y = (of_string "-4.1249"); z = (of_string "2.4880") }, (* O2'  *)
      { x = (of_string "8.5944"); y = (of_string "-4.2543"); z = (of_string "2.6981") }, (* H2'  *)
      { x = (of_string "5.5661"); y = (of_string "-5.3029"); z = (of_string "2.2009") }, (* C3'  *)
      { x = (of_string "5.0841"); y = (of_string "-6.0018"); z = (of_string "1.5172") }, (* H3'  *)
      { x = (of_string "4.9062"); y = (of_string "-4.0452"); z = (of_string "2.2042") }, (* O3'  *)
      { x = (of_string "7.6298"); y = (of_string "-7.6136"); z = (of_string "1.4752") }, (* N1   *)
      { x = (of_string "8.6945"); y = (of_string "-8.7046"); z = (of_string "-0.2857") }, (* N3   *)
      { x = (of_string "8.6943"); y = (of_string "-7.6514"); z = (of_string "0.6066") }, (* C2   *)
      { x = (of_string "7.7426"); y = (of_string "-9.6987"); z = (of_string "-0.3801") }, (* C4   *)
      { x = (of_string "6.6642"); y = (of_string "-9.5742"); z = (of_string "0.5722") }, (* C5   *)
      { x = (of_string "6.6391"); y = (of_string "-8.5592"); z = (of_string "1.4526") }, (* C6 *)
      (U (
      { x = (of_string "9.5840"); y = (of_string "-6.8186"); z = (of_string "0.6136") }, (* O2   *)
      { x = (of_string "7.8505"); y = (of_string "-10.5925"); z = (of_string "-1.2223") }, (* O4   *)
      { x = (of_string "9.4601"); y = (of_string "-8.7514"); z = (of_string "-0.9277") }, (* H3   *)
      { x = (of_string "5.9281"); y = (of_string "-10.2509"); z = (of_string "0.5782") }, (* H5   *)
      { x = (of_string "5.8831"); y = (of_string "-8.4931"); z = (of_string "2.1028") }) (* H6   *)
      )
    )

let rU03
  = N(
      {    a= (of_string "-0.4993"); b=(of_string "0.0476"); c=(of_string "0.8651"); (* dgf_base_tfo *)
           d=(of_string "0.8078"); e= (of_string "-0.3353"); f=(of_string "0.4847");
           g=(of_string "0.3132"); h=(of_string "0.9409"); i=(of_string "0.1290");
           tx=(of_string "6.2989"); ty= (of_string "-5.2303"); tz= (of_string "-3.8577") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "3.9938"); y = (of_string "-6.7042"); z = (of_string "1.9023") }, (* C5'  *)
      { x = (of_string "3.2332"); y = (of_string "-5.9343"); z = (of_string "2.0319") }, (* H5'  *)
      { x = (of_string "3.9666"); y = (of_string "-7.2863"); z = (of_string "0.9812") }, (* H5'' *)
      { x = (of_string "5.3098"); y = (of_string "-5.9546"); z = (of_string "1.8564") }, (* C4'  *)
      { x = (of_string "5.3863"); y = (of_string "-5.3702"); z = (of_string "0.9395") }, (* H4'  *)
      { x = (of_string "5.3851"); y = (of_string "-5.0642"); z = (of_string "3.0076") }, (* O4'  *)
      { x = (of_string "6.7315"); y = (of_string "-4.9724"); z = (of_string "3.4462") }, (* C1'  *)
      { x = (of_string "7.0033"); y = (of_string "-3.9202"); z = (of_string "3.3619") }, (* H1'  *)
      { x = (of_string "7.5997"); y = (of_string "-5.8018"); z = (of_string "2.4948") }, (* C2'  *)
      { x = (of_string "8.3627"); y = (of_string "-6.3254"); z = (of_string "3.0707") }, (* H2'' *)
      { x = (of_string "8.0410"); y = (of_string "-4.9501"); z = (of_string "1.4724") }, (* O2'  *)
      { x = (of_string "8.2781"); y = (of_string "-4.0644"); z = (of_string "1.7570") }, (* H2'  *)
      { x = (of_string "6.5701"); y = (of_string "-6.8129"); z = (of_string "1.9714") }, (* C3'  *)
      { x = (of_string "6.4186"); y = (of_string "-7.5809"); z = (of_string "2.7299") }, (* H3'  *)
      { x = (of_string "6.9357"); y = (of_string "-7.3841"); z = (of_string "0.7235") }, (* O3'  *)
      { x = (of_string "6.8024"); y = (of_string "-5.4718"); z = (of_string "4.8475") }, (* N1   *)
      { x = (of_string "7.9218"); y = (of_string "-5.5700"); z = (of_string "6.8877") }, (* N3   *)
      { x = (of_string "7.8908"); y = (of_string "-5.0886"); z = (of_string "5.5944") }, (* C2   *)
      { x = (of_string "6.9789"); y = (of_string "-6.3827"); z = (of_string "7.4823") }, (* C4   *)
      { x = (of_string "5.8742"); y = (of_string "-6.7319"); z = (of_string "6.6202") }, (* C5   *)
      { x = (of_string "5.8182"); y = (of_string "-6.2769"); z = (of_string "5.3570") }, (* C6 *)
      (U (
      { x = (of_string "8.7747"); y = (of_string "-4.3728"); z = (of_string "5.1568") }, (* O2   *)
      { x = (of_string "7.1154"); y = (of_string "-6.7509"); z = (of_string "8.6509") }, (* O4   *)
      { x = (of_string "8.7055"); y = (of_string "-5.3037"); z = (of_string "7.4491") }, (* H3   *)
      { x = (of_string "5.1416"); y = (of_string "-7.3178"); z = (of_string "6.9665") }, (* H5   *)
      { x = (of_string "5.0441"); y = (of_string "-6.5310"); z = (of_string "4.7784") }) (* H6   *)
      )
    )

let rU04
  = N(
      {    a= (of_string "-0.5669"); b= (of_string "-0.8012"); c=(of_string "0.1918"); (* dgf_base_tfo *)
           d= (of_string "-0.8129"); e=(of_string "0.5817"); f=(of_string "0.0273");
           g= (of_string "-0.1334"); h= (of_string "-0.1404"); i= (of_string "-0.9811");
           tx= (of_string "-0.3279"); ty=(of_string "8.3874"); tz=(of_string "0.3355") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "5.2416"); y = (of_string "-8.2422"); z = (of_string "2.8181") }, (* C5'  *)
      { x = (of_string "5.2050"); y = (of_string "-8.8128"); z = (of_string "1.8901") }, (* H5'  *)
      { x = (of_string "5.5368"); y = (of_string "-8.7738"); z = (of_string "3.7227") }, (* H5'' *)
      { x = (of_string "6.3232"); y = (of_string "-7.2037"); z = (of_string "2.6002") }, (* C4'  *)
      { x = (of_string "7.3048"); y = (of_string "-7.6757"); z = (of_string "2.5577") }, (* H4'  *)
      { x = (of_string "6.0635"); y = (of_string "-6.5092"); z = (of_string "1.3456") }, (* O4'  *)
      { x = (of_string "6.4697"); y = (of_string "-5.1547"); z = (of_string "1.4629") }, (* C1'  *)
      { x = (of_string "7.2354"); y = (of_string "-5.0043"); z = (of_string "0.7018") }, (* H1'  *)
      { x = (of_string "7.0856"); y = (of_string "-4.9610"); z = (of_string "2.8521") }, (* C2'  *)
      { x = (of_string "6.7777"); y = (of_string "-3.9935"); z = (of_string "3.2487") }, (* H2'' *)
      { x = (of_string "8.4627"); y = (of_string "-5.1992"); z = (of_string "2.7423") }, (* O2'  *)
      { x = (of_string "8.8693"); y = (of_string "-4.8638"); z = (of_string "1.9399") }, (* H2'  *)
      { x = (of_string "6.3877"); y = (of_string "-6.0809"); z = (of_string "3.6362") }, (* C3'  *)
      { x = (of_string "5.3770"); y = (of_string "-5.7562"); z = (of_string "3.8834") }, (* H3'  *)
      { x = (of_string "7.1024"); y = (of_string "-6.4754"); z = (of_string "4.7985") }, (* O3'  *)
      { x = (of_string "5.2764"); y = (of_string "-4.2883"); z = (of_string "1.2538") }, (* N1   *)
      { x = (of_string "3.8961"); y = (of_string "-3.0896"); z = (of_string "-0.1893") }, (* N3   *)
      { x = (of_string "5.0095"); y = (of_string "-3.8907"); z = (of_string "-0.0346") }, (* C2   *)
      { x = (of_string "3.0480"); y = (of_string "-2.6632"); z = (of_string "0.8116") }, (* C4   *)
      { x = (of_string "3.4093"); y = (of_string "-3.1310"); z = (of_string "2.1292") }, (* C5   *)
      { x = (of_string "4.4878"); y = (of_string "-3.9124"); z = (of_string "2.3088") }, (* C6 *)
      (U (
      { x = (of_string "5.7005"); y = (of_string "-4.2164"); z = (of_string "-0.9842") }, (* O2   *)
      { x = (of_string "2.0800"); y = (of_string "-1.9458"); z = (of_string "0.5503") }, (* O4   *)
      { x = (of_string "3.6834"); y = (of_string "-2.7882"); z = (of_string "-1.1190") }, (* H3   *)
      { x = (of_string "2.8508"); y = (of_string "-2.8721"); z = (of_string "2.9172") }, (* H5   *)
      { x = (of_string "4.7188"); y = (of_string "-4.2247"); z = (of_string "3.2295") }) (* H6   *)
      )
    )

let rU05
  = N(
      {    a= (of_string "-0.6298"); b=(of_string "0.0246"); c=(of_string "0.7763"); (* dgf_base_tfo *)
           d= (of_string "-0.5226"); e= (of_string "-0.7529"); f= (of_string "-0.4001");
           g=(of_string "0.5746"); h= (of_string "-0.6577"); i=(of_string "0.4870");
           tx= (of_string "-0.0208"); ty= (of_string "-3.4598"); tz= (of_string "-9.6882") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "4.3825"); y = (of_string "-6.6585"); z = (of_string "4.0489") }, (* C5'  *)
      { x = (of_string "4.6841"); y = (of_string "-7.2019"); z = (of_string "4.9443") }, (* H5'  *)
      { x = (of_string "3.6189"); y = (of_string "-5.8889"); z = (of_string "4.1625") }, (* H5'' *)
      { x = (of_string "5.6255"); y = (of_string "-5.9175"); z = (of_string "3.5998") }, (* C4'  *)
      { x = (of_string "5.8732"); y = (of_string "-5.1228"); z = (of_string "4.3034") }, (* H4'  *)
      { x = (of_string "6.7337"); y = (of_string "-6.8605"); z = (of_string "3.5222") }, (* O4'  *)
      { x = (of_string "7.5932"); y = (of_string "-6.4923"); z = (of_string "2.4548") }, (* C1'  *)
      { x = (of_string "8.5661"); y = (of_string "-6.2983"); z = (of_string "2.9064") }, (* H1'  *)
      { x = (of_string "7.0527"); y = (of_string "-5.2012"); z = (of_string "1.8322") }, (* C2'  *)
      { x = (of_string "7.1627"); y = (of_string "-5.2525"); z = (of_string "0.7490") }, (* H2'' *)
      { x = (of_string "7.6666"); y = (of_string "-4.1249"); z = (of_string "2.4880") }, (* O2'  *)
      { x = (of_string "8.5944"); y = (of_string "-4.2543"); z = (of_string "2.6981") }, (* H2'  *)
      { x = (of_string "5.5661"); y = (of_string "-5.3029"); z = (of_string "2.2009") }, (* C3'  *)
      { x = (of_string "5.0841"); y = (of_string "-6.0018"); z = (of_string "1.5172") }, (* H3'  *)
      { x = (of_string "4.9062"); y = (of_string "-4.0452"); z = (of_string "2.2042") }, (* O3'  *)
      { x = (of_string "7.6298"); y = (of_string "-7.6136"); z = (of_string "1.4752") }, (* N1   *)
      { x = (of_string "8.5977"); y = (of_string "-9.5977"); z = (of_string "0.7329") }, (* N3   *)
      { x = (of_string "8.5951"); y = (of_string "-8.5745"); z = (of_string "1.6594") }, (* C2   *)
      { x = (of_string "7.7372"); y = (of_string "-9.7371"); z = (of_string "-0.3364") }, (* C4   *)
      { x = (of_string "6.7596"); y = (of_string "-8.6801"); z = (of_string "-0.4476") }, (* C5   *)
      { x = (of_string "6.7338"); y = (of_string "-7.6721"); z = (of_string "0.4408") }, (* C6 *)
      (U (
      { x = (of_string "9.3993"); y = (of_string "-8.5377"); z = (of_string "2.5743") }, (* O2   *)
      { x = (of_string "7.8374"); y = (of_string "-10.6990"); z = (of_string "-1.1008") }, (* O4   *)
      { x = (of_string "9.2924"); y = (of_string "-10.3081"); z = (of_string "0.8477") }, (* H3   *)
      { x = (of_string "6.0932"); y = (of_string "-8.6982"); z = (of_string "-1.1929") }, (* H5   *)
      { x = (of_string "6.0481"); y = (of_string "-6.9515"); z = (of_string "0.3446") }) (* H6   *)
      )
    )

let rU06
  = N(
      {    a= (of_string "-0.9837"); b=(of_string "0.0476"); c= (of_string "-0.1733"); (* dgf_base_tfo *)
           d= (of_string "-0.1792"); e= (of_string "-0.3353"); f=(of_string "0.9249");
           g= (of_string "-0.0141"); h=(of_string "0.9409"); i=(of_string "0.3384");
           tx=(of_string "5.7793"); ty= (of_string "-5.2303"); tz=(of_string "4.5997") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "3.9938"); y = (of_string "-6.7042"); z = (of_string "1.9023") }, (* C5'  *)
      { x = (of_string "3.2332"); y = (of_string "-5.9343"); z = (of_string "2.0319") }, (* H5'  *)
      { x = (of_string "3.9666"); y = (of_string "-7.2863"); z = (of_string "0.9812") }, (* H5'' *)
      { x = (of_string "5.3098"); y = (of_string "-5.9546"); z = (of_string "1.8564") }, (* C4'  *)
      { x = (of_string "5.3863"); y = (of_string "-5.3702"); z = (of_string "0.9395") }, (* H4'  *)
      { x = (of_string "5.3851"); y = (of_string "-5.0642"); z = (of_string "3.0076") }, (* O4'  *)
      { x = (of_string "6.7315"); y = (of_string "-4.9724"); z = (of_string "3.4462") }, (* C1'  *)
      { x = (of_string "7.0033"); y = (of_string "-3.9202"); z = (of_string "3.3619") }, (* H1'  *)
      { x = (of_string "7.5997"); y = (of_string "-5.8018"); z = (of_string "2.4948") }, (* C2'  *)
      { x = (of_string "8.3627"); y = (of_string "-6.3254"); z = (of_string "3.0707") }, (* H2'' *)
      { x = (of_string "8.0410"); y = (of_string "-4.9501"); z = (of_string "1.4724") }, (* O2'  *)
      { x = (of_string "8.2781"); y = (of_string "-4.0644"); z = (of_string "1.7570") }, (* H2'  *)
      { x = (of_string "6.5701"); y = (of_string "-6.8129"); z = (of_string "1.9714") }, (* C3'  *)
      { x = (of_string "6.4186"); y = (of_string "-7.5809"); z = (of_string "2.7299") }, (* H3'  *)
      { x = (of_string "6.9357"); y = (of_string "-7.3841"); z = (of_string "0.7235") }, (* O3'  *)
      { x = (of_string "6.8024"); y = (of_string "-5.4718"); z = (of_string "4.8475") }, (* N1   *)
      { x = (of_string "6.6920"); y = (of_string "-5.0495"); z = (of_string "7.1354") }, (* N3   *)
      { x = (of_string "6.6201"); y = (of_string "-4.5500"); z = (of_string "5.8506") }, (* C2   *)
      { x = (of_string "6.9254"); y = (of_string "-6.3614"); z = (of_string "7.4926") }, (* C4   *)
      { x = (of_string "7.1046"); y = (of_string "-7.2543"); z = (of_string "6.3718") }, (* C5   *)
      { x = (of_string "7.0391"); y = (of_string "-6.7951"); z = (of_string "5.1106") }, (* C6 *)
      (U (
      { x = (of_string "6.4083"); y = (of_string "-3.3696"); z = (of_string "5.6340") }, (* O2   *)
      { x = (of_string "6.9679"); y = (of_string "-6.6901"); z = (of_string "8.6800") }, (* O4   *)
      { x = (of_string "6.5626"); y = (of_string "-4.3957"); z = (of_string "7.8812") }, (* H3   *)
      { x = (of_string "7.2781"); y = (of_string "-8.2254"); z = (of_string "6.5350") }, (* H5   *)
      { x = (of_string "7.1657"); y = (of_string "-7.4312"); z = (of_string "4.3503") }) (* H6   *)
      )
    )

let rU07
  = N(
      {    a= (of_string "-0.9434"); b=(of_string "0.3172"); c=(of_string "0.0971"); (* dgf_base_tfo *)
           d=(of_string "0.2294"); e=(of_string "0.4125"); f=(of_string "0.8816");
           g=(of_string "0.2396"); h=(of_string "0.8539"); i= (of_string "-0.4619");
           tx=(of_string "8.3625"); ty= (of_string "-52.7147"); tz=(of_string "1.3745") },
      {    a=(of_string "0.2765"); b= (of_string "-0.1121"); c= (of_string "-0.9545"); (* P_O3'_275_tfo *)
           d= (of_string "-0.8297"); e=(of_string "0.4733"); f= (of_string "-0.2959");
           g=(of_string "0.4850"); h=(of_string "0.8737"); i=(of_string "0.0379");
           tx= (of_string "-14.7774"); ty= (of_string "-45.2464"); tz=(of_string "21.9088") },
      {    a=(of_string "0.1063"); b= (of_string "-0.6334"); c= (of_string "-0.7665"); (* P_O3'_180_tfo *)
           d= (of_string "-0.5932"); e= (of_string "-0.6591"); f=(of_string "0.4624");
           g= (of_string "-0.7980"); h=(of_string "0.4055"); i= (of_string "-0.4458");
           tx=(of_string "43.7634"); ty=(of_string "4.3296"); tz=(of_string "28.4890") },
      {    a=(of_string "0.7136"); b= (of_string "-0.5032"); c= (of_string "-0.4873"); (* P_O3'_60_tfo *)
           d=(of_string "0.6803"); e=(of_string "0.3317"); f=(of_string "0.6536");
           g= (of_string "-0.1673"); h= (of_string "-0.7979"); i=(of_string "0.5791");
           tx= (of_string "-17.1858"); ty=(of_string "41.4390"); tz= (of_string "-27.0751") },
      { x = (of_string "21.3880"); y = (of_string "15.0780"); z = (of_string "45.5770") }, (* P    *)
      { x = (of_string "21.9980"); y = (of_string "14.5500"); z = (of_string "46.8210") }, (* O1P  *)
      { x = (of_string "21.1450"); y = (of_string "14.0270"); z = (of_string "44.5420") }, (* O2P  *)
      { x = (of_string "22.1250"); y = (of_string "16.3600"); z = (of_string "44.9460") }, (* O5'  *)
      { x = (of_string "21.5037"); y = (of_string "16.8594"); z = (of_string "43.7323") }, (* C5'  *)
      { x = (of_string "20.8147"); y = (of_string "17.6663"); z = (of_string "43.9823") }, (* H5'  *)
      { x = (of_string "21.1086"); y = (of_string "16.0230"); z = (of_string "43.1557") }, (* H5'' *)
      { x = (of_string "22.5654"); y = (of_string "17.4874"); z = (of_string "42.8616") }, (* C4'  *)
      { x = (of_string "22.1584"); y = (of_string "17.7243"); z = (of_string "41.8785") }, (* H4'  *)
      { x = (of_string "23.0557"); y = (of_string "18.6826"); z = (of_string "43.4751") }, (* O4'  *)
      { x = (of_string "24.4788"); y = (of_string "18.6151"); z = (of_string "43.6455") }, (* C1'  *)
      { x = (of_string "24.9355"); y = (of_string "19.0840"); z = (of_string "42.7739") }, (* H1'  *)
      { x = (of_string "24.7958"); y = (of_string "17.1427"); z = (of_string "43.6474") }, (* C2'  *)
      { x = (of_string "24.5652"); y = (of_string "16.7400"); z = (of_string "44.6336") }, (* H2'' *)
      { x = (of_string "26.1041"); y = (of_string "16.8773"); z = (of_string "43.2455") }, (* O2'  *)
      { x = (of_string "26.7516"); y = (of_string "17.5328"); z = (of_string "43.5149") }, (* H2'  *)
      { x = (of_string "23.8109"); y = (of_string "16.5979"); z = (of_string "42.6377") }, (* C3'  *)
      { x = (of_string "23.5756"); y = (of_string "15.5686"); z = (of_string "42.9084") }, (* H3'  *)
      { x = (of_string "24.2890"); y = (of_string "16.7447"); z = (of_string "41.2729") }, (* O3'  *)
      { x = (of_string "24.9420"); y = (of_string "19.2174"); z = (of_string "44.8923") }, (* N1   *)
      { x = (of_string "25.2655"); y = (of_string "20.5636"); z = (of_string "44.8883") }, (* N3   *)
      { x = (of_string "25.1663"); y = (of_string "21.2219"); z = (of_string "43.8561") }, (* C2   *)
      { x = (of_string "25.6911"); y = (of_string "21.1219"); z = (of_string "46.0494") }, (* C4   *)
      { x = (of_string "25.8051"); y = (of_string "20.4068"); z = (of_string "47.2048") }, (* C5   *)
      { x = (of_string "26.2093"); y = (of_string "20.9962"); z = (of_string "48.2534") }, (* C6 *)
      (U (
      { x = (of_string "25.4692"); y = (of_string "19.0221"); z = (of_string "47.2053") }, (* O2   *)
      { x = (of_string "25.0502"); y = (of_string "18.4827"); z = (of_string "46.0370") }, (* O4   *)
      { x = (of_string "25.9599"); y = (of_string "22.1772"); z = (of_string "46.0966") }, (* H3   *)
      { x = (of_string "25.5545"); y = (of_string "18.4409"); z = (of_string "48.1234") }, (* H5   *)
      { x = (of_string "24.7854"); y = (of_string "17.4265"); z = (of_string "45.9883") }) (* H6   *)
      )
    )

let rU08
  = N(
      {    a= (of_string "-0.0080"); b= (of_string "-0.7928"); c=(of_string "0.6094"); (* dgf_base_tfo *)
           d= (of_string "-0.7512"); e=(of_string "0.4071"); f=(of_string "0.5197");
           g= (of_string "-0.6601"); h= (of_string "-0.4536"); i= (of_string "-0.5988");
           tx=(of_string "44.1482"); ty=(of_string "30.7036"); tz=(of_string "2.1088") },
      {    a=(of_string "0.2765"); b= (of_string "-0.1121"); c= (of_string "-0.9545"); (* P_O3'_275_tfo *)
           d= (of_string "-0.8297"); e=(of_string "0.4733"); f= (of_string "-0.2959");
           g=(of_string "0.4850"); h=(of_string "0.8737"); i=(of_string "0.0379");
           tx= (of_string "-14.7774"); ty= (of_string "-45.2464"); tz=(of_string "21.9088") },
      {    a=(of_string "0.1063"); b= (of_string "-0.6334"); c= (of_string "-0.7665"); (* P_O3'_180_tfo *)
           d= (of_string "-0.5932"); e= (of_string "-0.6591"); f=(of_string "0.4624");
           g= (of_string "-0.7980"); h=(of_string "0.4055"); i= (of_string "-0.4458");
           tx=(of_string "43.7634"); ty=(of_string "4.3296"); tz=(of_string "28.4890") },
      {    a=(of_string "0.7136"); b= (of_string "-0.5032"); c= (of_string "-0.4873"); (* P_O3'_60_tfo *)
           d=(of_string "0.6803"); e=(of_string "0.3317"); f=(of_string "0.6536");
           g= (of_string "-0.1673"); h= (of_string "-0.7979"); i=(of_string "0.5791");
           tx= (of_string "-17.1858"); ty=(of_string "41.4390"); tz= (of_string "-27.0751") },
      { x = (of_string "21.3880"); y = (of_string "15.0780"); z = (of_string "45.5770") }, (* P    *)
      { x = (of_string "21.9980"); y = (of_string "14.5500"); z = (of_string "46.8210") }, (* O1P  *)
      { x = (of_string "21.1450"); y = (of_string "14.0270"); z = (of_string "44.5420") }, (* O2P  *)
      { x = (of_string "22.1250"); y = (of_string "16.3600"); z = (of_string "44.9460") }, (* O5'  *)
      { x = (of_string "23.5096"); y = (of_string "16.1227"); z = (of_string "44.5783") }, (* C5'  *)
      { x = (of_string "23.5649"); y = (of_string "15.8588"); z = (of_string "43.5222") }, (* H5'  *)
      { x = (of_string "23.9621"); y = (of_string "15.4341"); z = (of_string "45.2919") }, (* H5'' *)
      { x = (of_string "24.2805"); y = (of_string "17.4138"); z = (of_string "44.7151") }, (* C4'  *)
      { x = (of_string "25.3492"); y = (of_string "17.2309"); z = (of_string "44.6030") }, (* H4'  *)
      { x = (of_string "23.8497"); y = (of_string "18.3471"); z = (of_string "43.7208") }, (* O4'  *)
      { x = (of_string "23.4090"); y = (of_string "19.5681"); z = (of_string "44.3321") }, (* C1'  *)
      { x = (of_string "24.2595"); y = (of_string "20.2496"); z = (of_string "44.3524") }, (* H1'  *)
      { x = (of_string "23.0418"); y = (of_string "19.1813"); z = (of_string "45.7407") }, (* C2'  *)
      { x = (of_string "22.0532"); y = (of_string "18.7224"); z = (of_string "45.7273") }, (* H2'' *)
      { x = (of_string "23.1307"); y = (of_string "20.2521"); z = (of_string "46.6291") }, (* O2'  *)
      { x = (of_string "22.8888"); y = (of_string "21.1051"); z = (of_string "46.2611") }, (* H2'  *)
      { x = (of_string "24.0799"); y = (of_string "18.1326"); z = (of_string "46.0700") }, (* C3'  *)
      { x = (of_string "23.6490"); y = (of_string "17.4370"); z = (of_string "46.7900") }, (* H3'  *)
      { x = (of_string "25.3329"); y = (of_string "18.7227"); z = (of_string "46.5109") }, (* O3'  *)
      { x = (of_string "22.2515"); y = (of_string "20.1624"); z = (of_string "43.6698") }, (* N1   *)
      { x = (of_string "22.4760"); y = (of_string "21.0609"); z = (of_string "42.6406") }, (* N3   *)
      { x = (of_string "23.6229"); y = (of_string "21.3462"); z = (of_string "42.3061") }, (* C2   *)
      { x = (of_string "21.3986"); y = (of_string "21.6081"); z = (of_string "42.0236") }, (* C4   *)
      { x = (of_string "20.1189"); y = (of_string "21.3012"); z = (of_string "42.3804") }, (* C5   *)
      { x = (of_string "19.1599"); y = (of_string "21.8516"); z = (of_string "41.7578") }, (* C6 *)
      (U (
      { x = (of_string "19.8919"); y = (of_string "20.3745"); z = (of_string "43.4387") }, (* O2   *)
      { x = (of_string "20.9790"); y = (of_string "19.8423"); z = (of_string "44.0440") }, (* O4   *)
      { x = (of_string "21.5235"); y = (of_string "22.3222"); z = (of_string "41.2097") }, (* H3   *)
      { x = (of_string "18.8732"); y = (of_string "20.1200"); z = (of_string "43.7312") }, (* H5   *)
      { x = (of_string "20.8545"); y = (of_string "19.1313"); z = (of_string "44.8608") }) (* H6   *)
      )
    )

let rU09
  = N(
      {    a= (of_string "-0.0317"); b=(of_string "0.1374"); c=(of_string "0.9900"); (* dgf_base_tfo *)
           d= (of_string "-0.3422"); e= (of_string "-0.9321"); f=(of_string "0.1184");
           g=(of_string "0.9391"); h= (of_string "-0.3351"); i=(of_string "0.0765");
           tx= (of_string "-32.1929"); ty=(of_string "25.8198"); tz= (of_string "-28.5088") },
      {    a=(of_string "0.2765"); b= (of_string "-0.1121"); c= (of_string "-0.9545"); (* P_O3'_275_tfo *)
           d= (of_string "-0.8297"); e=(of_string "0.4733"); f= (of_string "-0.2959");
           g=(of_string "0.4850"); h=(of_string "0.8737"); i=(of_string "0.0379");
           tx= (of_string "-14.7774"); ty= (of_string "-45.2464"); tz=(of_string "21.9088") },
      {    a=(of_string "0.1063"); b= (of_string "-0.6334"); c= (of_string "-0.7665"); (* P_O3'_180_tfo *)
           d= (of_string "-0.5932"); e= (of_string "-0.6591"); f=(of_string "0.4624");
           g= (of_string "-0.7980"); h=(of_string "0.4055"); i= (of_string "-0.4458");
           tx=(of_string "43.7634"); ty=(of_string "4.3296"); tz=(of_string "28.4890") },
      {    a=(of_string "0.7136"); b= (of_string "-0.5032"); c= (of_string "-0.4873"); (* P_O3'_60_tfo *)
           d=(of_string "0.6803"); e=(of_string "0.3317"); f=(of_string "0.6536");
           g= (of_string "-0.1673"); h= (of_string "-0.7979"); i=(of_string "0.5791");
           tx= (of_string "-17.1858"); ty=(of_string "41.4390"); tz= (of_string "-27.0751") },
      { x = (of_string "21.3880"); y = (of_string "15.0780"); z = (of_string "45.5770") }, (* P    *)
      { x = (of_string "21.9980"); y = (of_string "14.5500"); z = (of_string "46.8210") }, (* O1P  *)
      { x = (of_string "21.1450"); y = (of_string "14.0270"); z = (of_string "44.5420") }, (* O2P  *)
      { x = (of_string "22.1250"); y = (of_string "16.3600"); z = (of_string "44.9460") }, (* O5'  *)
      { x = (of_string "21.5037"); y = (of_string "16.8594"); z = (of_string "43.7323") }, (* C5'  *)
      { x = (of_string "20.8147"); y = (of_string "17.6663"); z = (of_string "43.9823") }, (* H5'  *)
      { x = (of_string "21.1086"); y = (of_string "16.0230"); z = (of_string "43.1557") }, (* H5'' *)
      { x = (of_string "22.5654"); y = (of_string "17.4874"); z = (of_string "42.8616") }, (* C4'  *)
      { x = (of_string "23.0565"); y = (of_string "18.3036"); z = (of_string "43.3915") }, (* H4'  *)
      { x = (of_string "23.5375"); y = (of_string "16.5054"); z = (of_string "42.4925") }, (* O4'  *)
      { x = (of_string "23.6574"); y = (of_string "16.4257"); z = (of_string "41.0649") }, (* C1'  *)
      { x = (of_string "24.4701"); y = (of_string "17.0882"); z = (of_string "40.7671") }, (* H1'  *)
      { x = (of_string "22.3525"); y = (of_string "16.9643"); z = (of_string "40.5396") }, (* C2'  *)
      { x = (of_string "21.5993"); y = (of_string "16.1799"); z = (of_string "40.6133") }, (* H2'' *)
      { x = (of_string "22.4693"); y = (of_string "17.4849"); z = (of_string "39.2515") }, (* O2'  *)
      { x = (of_string "23.0899"); y = (of_string "17.0235"); z = (of_string "38.6827") }, (* H2'  *)
      { x = (of_string "22.0341"); y = (of_string "18.0633"); z = (of_string "41.5279") }, (* C3'  *)
      { x = (of_string "20.9509"); y = (of_string "18.1709"); z = (of_string "41.5846") }, (* H3'  *)
      { x = (of_string "22.7249"); y = (of_string "19.3020"); z = (of_string "41.2100") }, (* O3'  *)
      { x = (of_string "23.8580"); y = (of_string "15.0648"); z = (of_string "40.5757") }, (* N1   *)
      { x = (of_string "25.1556"); y = (of_string "14.5982"); z = (of_string "40.4523") }, (* N3   *)
      { x = (of_string "26.1047"); y = (of_string "15.3210"); z = (of_string "40.7448") }, (* C2   *)
      { x = (of_string "25.3391"); y = (of_string "13.3315"); z = (of_string "40.0020") }, (* C4   *)
      { x = (of_string "24.2974"); y = (of_string "12.5148"); z = (of_string "39.6749") }, (* C5   *)
      { x = (of_string "24.5450"); y = (of_string "11.3410"); z = (of_string "39.2610") }, (* C6 *)
      (U (
      { x = (of_string "22.9633"); y = (of_string "12.9979"); z = (of_string "39.8053") }, (* O2   *)
      { x = (of_string "22.8009"); y = (of_string "14.2648"); z = (of_string "40.2524") }, (* O4   *)
      { x = (of_string "26.3414"); y = (of_string "12.9194"); z = (of_string "39.8855") }, (* H3   *)
      { x = (of_string "22.1227"); y = (of_string "12.3533"); z = (of_string "39.5486") }, (* H5   *)
      { x = (of_string "21.7989"); y = (of_string "14.6788"); z = (of_string "40.3650") }) (* H6   *)
      )
    )

let rU10
  = N(
      {    a= (of_string "-0.9674"); b=(of_string "0.1021"); c= (of_string "-0.2318"); (* dgf_base_tfo *)
           d= (of_string "-0.2514"); e= (of_string "-0.2766"); f=(of_string "0.9275");
           g=(of_string "0.0306"); h=(of_string "0.9555"); i=(of_string "0.2933");
           tx=(of_string "27.8571"); ty= (of_string "-42.1305"); tz= (of_string "-24.4563") },
      {    a=(of_string "0.2765"); b= (of_string "-0.1121"); c= (of_string "-0.9545"); (* P_O3'_275_tfo *)
           d= (of_string "-0.8297"); e=(of_string "0.4733"); f= (of_string "-0.2959");
           g=(of_string "0.4850"); h=(of_string "0.8737"); i=(of_string "0.0379");
           tx= (of_string "-14.7774"); ty= (of_string "-45.2464"); tz=(of_string "21.9088") },
      {    a=(of_string "0.1063"); b= (of_string "-0.6334"); c= (of_string "-0.7665"); (* P_O3'_180_tfo *)
           d= (of_string "-0.5932"); e= (of_string "-0.6591"); f=(of_string "0.4624");
           g= (of_string "-0.7980"); h=(of_string "0.4055"); i= (of_string "-0.4458");
           tx=(of_string "43.7634"); ty=(of_string "4.3296"); tz=(of_string "28.4890") },
      {    a=(of_string "0.7136"); b= (of_string "-0.5032"); c= (of_string "-0.4873"); (* P_O3'_60_tfo *)
           d=(of_string "0.6803"); e=(of_string "0.3317"); f=(of_string "0.6536");
           g= (of_string "-0.1673"); h= (of_string "-0.7979"); i=(of_string "0.5791");
           tx= (of_string "-17.1858"); ty=(of_string "41.4390"); tz= (of_string "-27.0751") },
      { x = (of_string "21.3880"); y = (of_string "15.0780"); z = (of_string "45.5770") }, (* P    *)
      { x = (of_string "21.9980"); y = (of_string "14.5500"); z = (of_string "46.8210") }, (* O1P  *)
      { x = (of_string "21.1450"); y = (of_string "14.0270"); z = (of_string "44.5420") }, (* O2P  *)
      { x = (of_string "22.1250"); y = (of_string "16.3600"); z = (of_string "44.9460") }, (* O5'  *)
      { x = (of_string "23.5096"); y = (of_string "16.1227"); z = (of_string "44.5783") }, (* C5'  *)
      { x = (of_string "23.5649"); y = (of_string "15.8588"); z = (of_string "43.5222") }, (* H5'  *)
      { x = (of_string "23.9621"); y = (of_string "15.4341"); z = (of_string "45.2919") }, (* H5'' *)
      { x = (of_string "24.2805"); y = (of_string "17.4138"); z = (of_string "44.7151") }, (* C4'  *)
      { x = (of_string "23.8509"); y = (of_string "18.1819"); z = (of_string "44.0720") }, (* H4'  *)
      { x = (of_string "24.2506"); y = (of_string "17.8583"); z = (of_string "46.0741") }, (* O4'  *)
      { x = (of_string "25.5830"); y = (of_string "18.0320"); z = (of_string "46.5775") }, (* C1'  *)
      { x = (of_string "25.8569"); y = (of_string "19.0761"); z = (of_string "46.4256") }, (* H1'  *)
      { x = (of_string "26.4410"); y = (of_string "17.1555"); z = (of_string "45.7033") }, (* C2'  *)
      { x = (of_string "26.3459"); y = (of_string "16.1253"); z = (of_string "46.0462") }, (* H2'' *)
      { x = (of_string "27.7649"); y = (of_string "17.5888"); z = (of_string "45.6478") }, (* O2'  *)
      { x = (of_string "28.1004"); y = (of_string "17.9719"); z = (of_string "46.4616") }, (* H2'  *)
      { x = (of_string "25.7796"); y = (of_string "17.2997"); z = (of_string "44.3513") }, (* C3'  *)
      { x = (of_string "25.9478"); y = (of_string "16.3824"); z = (of_string "43.7871") }, (* H3'  *)
      { x = (of_string "26.2154"); y = (of_string "18.4984"); z = (of_string "43.6541") }, (* O3'  *)
      { x = (of_string "25.7321"); y = (of_string "17.6281"); z = (of_string "47.9726") }, (* N1   *)
      { x = (of_string "25.5136"); y = (of_string "18.5779"); z = (of_string "48.9560") }, (* N3   *)
      { x = (of_string "25.2079"); y = (of_string "19.7276"); z = (of_string "48.6503") }, (* C2   *)
      { x = (of_string "25.6482"); y = (of_string "18.1987"); z = (of_string "50.2518") }, (* C4   *)
      { x = (of_string "25.9847"); y = (of_string "16.9266"); z = (of_string "50.6092") }, (* C5   *)
      { x = (of_string "26.0918"); y = (of_string "16.6439"); z = (of_string "51.8416") }, (* C6 *)
      (U (
      { x = (of_string "26.2067"); y = (of_string "15.9515"); z = (of_string "49.5943") }, (* O2   *)
      { x = (of_string "26.0713"); y = (of_string "16.3497"); z = (of_string "48.3080") }, (* O4   *)
      { x = (of_string "25.4890"); y = (of_string "18.9105"); z = (of_string "51.0618") }, (* H3   *)
      { x = (of_string "26.4742"); y = (of_string "14.9310"); z = (of_string "49.8682") }, (* H5   *)
      { x = (of_string "26.2346"); y = (of_string "15.6394"); z = (of_string "47.4975") }) (* H6   *)
      )
    )

let rUs = [rU01;rU02;rU03;rU04;rU05;rU06;rU07;rU08;rU09;rU10]

let rG'
  = N(
      {    a= (of_string "-0.2067"); b= (of_string "-0.0264"); c=(of_string "0.9780"); (* dgf_base_tfo *)
           d=(of_string "0.9770"); e= (of_string "-0.0586"); f=(of_string "0.2049");
           g=(of_string "0.0519"); h=(of_string "0.9979"); i=(of_string "0.0379");
           tx=(of_string "1.0331"); ty= (of_string "-46.8078"); tz= (of_string "-36.4742") },
      {    a= (of_string "-0.8644"); b= (of_string "-0.4956"); c= (of_string "-0.0851"); (* P_O3'_275_tfo *)
           d= (of_string "-0.0427"); e=(of_string "0.2409"); f= (of_string "-0.9696");
           g=(of_string "0.5010"); h= (of_string "-0.8345"); i= (of_string "-0.2294");
           tx=(of_string "4.0167"); ty=(of_string "54.5377"); tz=(of_string "12.4779") },
      {    a=(of_string "0.3706"); b= (of_string "-0.6167"); c=(of_string "0.6945"); (* P_O3'_180_tfo *)
           d= (of_string "-0.2867"); e= (of_string "-0.7872"); f= (of_string "-0.5460");
           g=(of_string "0.8834"); h=(of_string "0.0032"); i= (of_string "-0.4686");
           tx= (of_string "-52.9020"); ty=(of_string "18.6313"); tz= (of_string "-0.6709") },
      {    a=(of_string "0.4155"); b=(of_string "0.9025"); c= (of_string "-0.1137"); (* P_O3'_60_tfo *)
           d=(of_string "0.9040"); e= (of_string "-0.4236"); f= (of_string "-0.0582");
           g= (of_string "-0.1007"); h= (of_string "-0.0786"); i= (of_string "-0.9918");
           tx= (of_string "-7.6624"); ty= (of_string "-25.2080"); tz=(of_string "49.5181") },
      { x = (of_string "31.3810"); y = (of_string "0.1400"); z = (of_string "47.5810") }, (* P    *)
      { x = (of_string "29.9860"); y = (of_string "0.6630"); z = (of_string "47.6290") }, (* O1P  *)
      { x = (of_string "31.7210"); y = (of_string "-0.6460"); z = (of_string "48.8090") }, (* O2P  *)
      { x = (of_string "32.4940"); y = (of_string "1.2540"); z = (of_string "47.2740") }, (* O5'  *)
      { x = (of_string "32.1610"); y = (of_string "2.2370"); z = (of_string "46.2560") }, (* C5'  *)
      { x = (of_string "31.2986"); y = (of_string "2.8190"); z = (of_string "46.5812") }, (* H5'  *)
      { x = (of_string "32.0980"); y = (of_string "1.7468"); z = (of_string "45.2845") }, (* H5'' *)
      { x = (of_string "33.3476"); y = (of_string "3.1959"); z = (of_string "46.1947") }, (* C4'  *)
      { x = (of_string "33.2668"); y = (of_string "3.8958"); z = (of_string "45.3630") }, (* H4'  *)
      { x = (of_string "33.3799"); y = (of_string "3.9183"); z = (of_string "47.4216") }, (* O4'  *)
      { x = (of_string "34.6515"); y = (of_string "3.7222"); z = (of_string "48.0398") }, (* C1'  *)
      { x = (of_string "35.2947"); y = (of_string "4.5412"); z = (of_string "47.7180") }, (* H1'  *)
      { x = (of_string "35.1756"); y = (of_string "2.4228"); z = (of_string "47.4827") }, (* C2'  *)
      { x = (of_string "34.6778"); y = (of_string "1.5937"); z = (of_string "47.9856") }, (* H2'' *)
      { x = (of_string "36.5631"); y = (of_string "2.2672"); z = (of_string "47.4798") }, (* O2'  *)
      { x = (of_string "37.0163"); y = (of_string "2.6579"); z = (of_string "48.2305") }, (* H2'  *)
      { x = (of_string "34.6953"); y = (of_string "2.5043"); z = (of_string "46.0448") }, (* C3'  *)
      { x = (of_string "34.5444"); y = (of_string "1.4917"); z = (of_string "45.6706") }, (* H3'  *)
      { x = (of_string "35.6679"); y = (of_string "3.3009"); z = (of_string "45.3487") }, (* O3'  *)
      { x = (of_string "37.4804"); y = (of_string "4.0914"); z = (of_string "52.2559") }, (* N1   *)
      { x = (of_string "36.9670"); y = (of_string "4.1312"); z = (of_string "49.9281") }, (* N3   *)
      { x = (of_string "37.8045"); y = (of_string "4.2519"); z = (of_string "50.9550") }, (* C2   *)
      { x = (of_string "35.7171"); y = (of_string "3.8264"); z = (of_string "50.3222") }, (* C4   *)
      { x = (of_string "35.2668"); y = (of_string "3.6420"); z = (of_string "51.6115") }, (* C5   *)
      { x = (of_string "36.2037"); y = (of_string "3.7829"); z = (of_string "52.6706") }, (* C6 *)
      (G (
      { x = (of_string "39.0869"); y = (of_string "4.5552"); z = (of_string "50.7092") }, (* N2   *)
      { x = (of_string "33.9075"); y = (of_string "3.3338"); z = (of_string "51.6102") }, (* N7   *)
      { x = (of_string "34.6126"); y = (of_string "3.6358"); z = (of_string "49.5108") }, (* N9   *)
      { x = (of_string "33.5805"); y = (of_string "3.3442"); z = (of_string "50.3425") }, (* C8   *)
      { x = (of_string "35.9958"); y = (of_string "3.6512"); z = (of_string "53.8724") }, (* O6   *)
      { x = (of_string "38.2106"); y = (of_string "4.2053"); z = (of_string "52.9295") }, (* H1   *)
      { x = (of_string "39.8218"); y = (of_string "4.6863"); z = (of_string "51.3896") }, (* H21  *)
      { x = (of_string "39.3420"); y = (of_string "4.6857"); z = (of_string "49.7407") }, (* H22  *)
      { x = (of_string "32.5194"); y = (of_string "3.1070"); z = (of_string "50.2664") }) (* H8   *)
      )
    )

let rU'
  = N(
      {    a= (of_string "-0.0109"); b=(of_string "0.5907"); c=(of_string "0.8068"); (* dgf_base_tfo *)
           d=(of_string "0.2217"); e= (of_string "-0.7853"); f=(of_string "0.5780");
           g=(of_string "0.9751"); h=(of_string "0.1852"); i= (of_string "-0.1224");
           tx= (of_string "-1.4225"); ty= (of_string "-11.0956"); tz= (of_string "-2.5217") },
      {    a= (of_string "-0.8313"); b= (of_string "-0.4738"); c= (of_string "-0.2906"); (* P_O3'_275_tfo *)
           d=(of_string "0.0649"); e=(of_string "0.4366"); f= (of_string "-0.8973");
           g=(of_string "0.5521"); h= (of_string "-0.7648"); i= (of_string "-0.3322");
           tx=(of_string "1.6833"); ty=(of_string "6.8060"); tz= (of_string "-7.0011") },
      {    a=(of_string "0.3445"); b= (of_string "-0.7630"); c=(of_string "0.5470"); (* P_O3'_180_tfo *)
           d= (of_string "-0.4628"); e= (of_string "-0.6450"); f= (of_string "-0.6082");
           g=(of_string "0.8168"); h= (of_string "-0.0436"); i= (of_string "-0.5753");
           tx= (of_string "-6.8179"); ty= (of_string "-3.9778"); tz= (of_string "-5.9887") },
      {    a=(of_string "0.5855"); b=(of_string "0.7931"); c= (of_string "-0.1682"); (* P_O3'_60_tfo *)
           d=(of_string "0.8103"); e= (of_string "-0.5790"); f=(of_string "0.0906");
           g= (of_string "-0.0255"); h= (of_string "-0.1894"); i= (of_string "-0.9816");
           tx=(of_string "6.1203"); ty= (of_string "-7.1051"); tz=(of_string "3.1984") },
      { x = (of_string "2.6760"); y = (of_string "-8.4960"); z = (of_string "3.2880") }, (* P    *)
      { x = (of_string "1.4950"); y = (of_string "-7.6230"); z = (of_string "3.4770") }, (* O1P  *)
      { x = (of_string "2.9490"); y = (of_string "-9.4640"); z = (of_string "4.3740") }, (* O2P  *)
      { x = (of_string "3.9730"); y = (of_string "-7.5950"); z = (of_string "3.0340") }, (* O5'  *)
      { x = (of_string "5.2430"); y = (of_string "-8.2420"); z = (of_string "2.8260") }, (* C5'  *)
      { x = (of_string "5.1974"); y = (of_string "-8.8497"); z = (of_string "1.9223") }, (* H5'  *)
      { x = (of_string "5.5548"); y = (of_string "-8.7348"); z = (of_string "3.7469") }, (* H5'' *)
      { x = (of_string "6.3140"); y = (of_string "-7.2060"); z = (of_string "2.5510") }, (* C4'  *)
      { x = (of_string "5.8744"); y = (of_string "-6.2116"); z = (of_string "2.4731") }, (* H4'  *)
      { x = (of_string "7.2798"); y = (of_string "-7.2260"); z = (of_string "3.6420") }, (* O4'  *)
      { x = (of_string "8.5733"); y = (of_string "-6.9410"); z = (of_string "3.1329") }, (* C1'  *)
      { x = (of_string "8.9047"); y = (of_string "-6.0374"); z = (of_string "3.6446") }, (* H1'  *)
      { x = (of_string "8.4429"); y = (of_string "-6.6596"); z = (of_string "1.6327") }, (* C2'  *)
      { x = (of_string "9.2880"); y = (of_string "-7.1071"); z = (of_string "1.1096") }, (* H2'' *)
      { x = (of_string "8.2502"); y = (of_string "-5.2799"); z = (of_string "1.4754") }, (* O2'  *)
      { x = (of_string "8.7676"); y = (of_string "-4.7284"); z = (of_string "2.0667") }, (* H2'  *)
      { x = (of_string "7.1642"); y = (of_string "-7.4416"); z = (of_string "1.3021") }, (* C3'  *)
      { x = (of_string "7.4125"); y = (of_string "-8.5002"); z = (of_string "1.2260") }, (* H3'  *)
      { x = (of_string "6.5160"); y = (of_string "-6.9772"); z = (of_string "0.1267") }, (* O3'  *)
      { x = (of_string "9.4531"); y = (of_string "-8.1107"); z = (of_string "3.4087") }, (* N1   *)
      { x = (of_string "11.5931"); y = (of_string "-9.0015"); z = (of_string "3.6357") }, (* N3   *)
      { x = (of_string "10.8101"); y = (of_string "-7.8950"); z = (of_string "3.3748") }, (* C2   *)
      { x = (of_string "11.1439"); y = (of_string "-10.2744"); z = (of_string "3.9206") }, (* C4   *)
      { x = (of_string "9.7056"); y = (of_string "-10.4026"); z = (of_string "3.9332") }, (* C5   *)
      { x = (of_string "8.9192"); y = (of_string "-9.3419"); z = (of_string "3.6833") }, (* C6 *)
      (U (
      { x = (of_string "11.3013"); y = (of_string "-6.8063"); z = (of_string "3.1326") }, (* O2   *)
      { x = (of_string "11.9431"); y = (of_string "-11.1876"); z = (of_string "4.1375") }, (* O4   *)
      { x = (of_string "12.5840"); y = (of_string "-8.8673"); z = (of_string "3.6158") }, (* H3   *)
      { x = (of_string "9.2891"); y = (of_string "-11.2898"); z = (of_string "4.1313") }, (* H5   *)
      { x = (of_string "7.9263"); y = (of_string "-9.4537"); z = (of_string "3.6977") }) (* H6   *)
      )
    )

(* -- PARTIAL INSTANTIATIONS ------------------------------------------------*)

type variable =
  { id : int;
    t : tfo;
    n : nuc }

let mk_var i t n = { id = i; t = t; n = n }

let absolute_pos v p = tfo_apply v.t p

let atom_pos atom v = absolute_pos v (atom v.n)

let rec get_var id = function
 | (v::lst) -> if id = v.id then v else get_var id lst
 | _ -> assert false

(* -- SEARCH ----------------------------------------------------------------*)

(* Sequential backtracking algorithm *)

let rec search (partial_inst : variable list) l constr =
  match l with
    [] -> [partial_inst]
  | (h::t) ->
      let rec try_assignments = function
        [] -> []
      | v::vs ->
          if constr v partial_inst then
            (search (v::partial_inst) t constr) @ (try_assignments vs)
          else
            try_assignments vs
      in
        try_assignments (h partial_inst)


(* -- DOMAINS ---------------------------------------------------------------*)

(* Primary structure:   strand A CUGCCACGUCUG, strand B CAGACGUGGCAG

   Secondary structure: strand A CUGCCACGUCUG
                                 ||||||||||||
                                 GACGGUGCAGAC strand B

   Tertiary structure:

      5' end of strand A C1----G12 3' end of strand B
                       U2-------A11
                      G3-------C10
                      C4-----G9
                       C5---G8
                          A6
                        G6-C7
                       C5----G8
                      A4-------U9
                      G3--------C10
                       A2-------U11
     5' end of strand B C1----G12 3' end of strand A

   "helix", "stacked" and "connected" describe the spatial relationship
   between two consecutive nucleotides. E.g. the nucleotides C1 and U2
   from the strand A.

   "wc" (stands for Watson-Crick and is a type of base-pairing),
   and "wc-dumas" describe the spatial relationship between
   nucleotides from two chains that are growing in opposite directions.
   E.g. the nucleotides C1 from strand A and G12 from strand B.
*)

(* Dynamic Domains *)

(* Given,
     "refnuc" a nucleotide which is already positioned,
     "nucl" the nucleotide to be placed,
     and "tfo" a transformation matrix which expresses the desired
     relationship between "refnuc" and "nucl",
   the function "dgf-base" computes the transformation matrix that
   places the nucleotide "nucl" in the given relationship to "refnuc".
*)

let
dgf_base tfo v nucl
  = let x = if is_A v.n then
                tfo_align (atom_pos nuc_C1' v)
                          (atom_pos rA_N9   v)
                          (atom_pos nuc_C4  v)
              else if is_C v.n then
                tfo_align (atom_pos nuc_C1' v)
                          (atom_pos nuc_N1  v)
                          (atom_pos nuc_C2  v)
              else if is_G v.n then
                tfo_align (atom_pos nuc_C1' v)
                          (atom_pos rG_N9   v)
                          (atom_pos nuc_C4  v)
              else
                tfo_align (atom_pos nuc_C1' v)
                          (atom_pos nuc_N1  v)
                          (atom_pos nuc_C2  v)
    in
      tfo_combine (nuc_dgf_base_tfo nucl)
                  (tfo_combine tfo (tfo_inv_ortho x))

(* Placement of first nucleotide. *)

let
reference n i partial_inst = [ mk_var i tfo_id n ]

(* The transformation matrix for wc is from:

   Chandrasekaran R. et al (1989) A Re-Examination of the Crystal
   Structure of A-DNA Using Fiber Diffraction Data. J. Biomol.
   Struct. & Dynamics 6(6):1189-1202.
*)

let wc_tfo
  = (
      {    a= (of_string "-1.0000"); b=(of_string "0.0028"); c= (of_string "-0.0019");
           d=(of_string "0.0028"); e=(of_string "0.3468"); f= (of_string "-0.9379");
           g= (of_string "-0.0019"); h= (of_string "-0.9379"); i= (of_string "-0.3468");
           tx= (of_string "-0.0080"); ty=(of_string "6.0730"); tz=(of_string "8.7208") }
    )

let
wc nucl i j partial_inst
  = [ mk_var i (dgf_base wc_tfo (get_var j partial_inst) nucl) nucl ]

let wc_dumas_tfo
  = (
      {    a= (of_string "-0.9737"); b= (of_string "-0.1834"); c=(of_string "0.1352");
           d= (of_string "-0.1779"); e=(of_string "0.2417"); f= (of_string "-0.9539");
           g=(of_string "0.1422"); h= (of_string "-0.9529"); i= (of_string "-0.2679");
           tx=(of_string "0.4837"); ty=(of_string "6.2649"); tz=(of_string "8.0285") }
    )

let
wc_dumas nucl i j partial_inst
  = [ mk_var i (dgf_base wc_dumas_tfo (get_var j partial_inst) nucl) nucl ]

let helix5'_tfo
  = (
      {    a=(of_string "0.9886"); b= (of_string "-0.0961"); c=(of_string "0.1156");
           d=(of_string "0.1424"); e=(of_string "0.8452"); f= (of_string "-0.5152");
           g= (of_string "-0.0482"); h=(of_string "0.5258"); i=(of_string "0.8492");
           tx= (of_string "-3.8737"); ty=(of_string "0.5480"); tz=(of_string "3.8024") }
    )

let
helix5' nucl i j partial_inst
  = [ mk_var i (dgf_base helix5'_tfo (get_var j partial_inst) nucl) nucl ]

let helix3'_tfo
  = (
      {    a=(of_string "0.9886"); b=(of_string "0.1424"); c= (of_string "-0.0482");
           d= (of_string "-0.0961"); e=(of_string "0.8452"); f=(of_string "0.5258");
           g=(of_string "0.1156"); h= (of_string "-0.5152"); i=(of_string "0.8492");
           tx=(of_string "3.4426"); ty=(of_string "2.0474"); tz= (of_string "-3.7042") }
    )

let
helix3' nucl i j partial_inst
  = [ mk_var i (dgf_base helix3'_tfo (get_var j partial_inst) nucl) nucl ]

let g37_a38_tfo
  = (
      {    a=(of_string "0.9991"); b=(of_string "0.0164"); c= (of_string "-0.0387");
           d= (of_string "-0.0375"); e=(of_string "0.7616"); f= (of_string "-0.6470");
           g=(of_string "0.0189"); h=(of_string "0.6478"); i=(of_string "0.7615");
           tx= (of_string "-3.3018"); ty=(of_string "0.9975"); tz=(of_string "2.5585") }
    )

let
g37_a38 nucl i j partial_inst
  = mk_var i (dgf_base g37_a38_tfo (get_var j partial_inst) nucl) nucl

let
stacked5' nucl i j partial_inst
  = (g37_a38 nucl i j partial_inst) :: (helix5' nucl i j partial_inst)

let a38_g37_tfo
  = (
      {    a=(of_string "0.9991"); b= (of_string "-0.0375"); c=(of_string "0.0189");
           d=(of_string "0.0164"); e=(of_string "0.7616"); f=(of_string "0.6478");
           g= (of_string "-0.0387"); h= (of_string "-0.6470"); i=(of_string "0.7615");
           tx=(of_string "3.3819"); ty=(of_string "0.7718"); tz= (of_string "-2.5321") }
    )

let
a38_g37 nucl i j partial_inst
  = mk_var i (dgf_base a38_g37_tfo (get_var j partial_inst) nucl) nucl

let
stacked3' nucl i j partial_inst
  = (a38_g37 nucl i j partial_inst) :: (helix3' nucl i j partial_inst)

let
p_o3' nucls i j partial_inst
  = let refnuc = get_var j partial_inst in
    let align = tfo_inv_ortho
                    (tfo_align (atom_pos nuc_O3' refnuc)
                               (atom_pos nuc_C3' refnuc)
                               (atom_pos nuc_C4' refnuc)) in
    let rec generate domains = function
      [] -> domains
    | n::ns ->
         generate
           ((mk_var i (tfo_combine (nuc_p_o3'_60_tfo n) align) n)::
            (mk_var i (tfo_combine (nuc_p_o3'_180_tfo n) align) n)::
            (mk_var i (tfo_combine (nuc_p_o3'_275_tfo n) align) n)::domains)
           ns
    in
      generate [] nucls

(* -- PROBLEM STATEMENT -----------------------------------------------------*)

(* Define anticodon problem -- Science 253:1255 Figure 3a, 3b and 3c *)

let
anticodon_domains
  = [
     reference rC  27;
     helix5'   rC  28 27;
     helix5'   rA  29 28;
     helix5'   rG  30 29;
     helix5'   rA  31 30;
     wc        rU  39 31;
     helix5'   rC  40 39;
     helix5'   rU  41 40;
     helix5'   rG  42 41;
     helix5'   rG  43 42;
     stacked3' rA  38 39;
     stacked3' rG  37 38;
     stacked3' rA  36 37;
     stacked3' rA  35 36;
     stacked3' rG  34 35; (* <-. Distance      *)
     p_o3'     rCs 32 31; (*   | Constraint    *)
     p_o3'     rUs 33 32  (* <-' (of_string "3.0") Angstroms *)
    ]

(* Anticodon constraint *)

let
anticodon_constraint v partial_inst =
  let rec dist j = let p = atom_pos nuc_P (get_var j partial_inst) in
                   let o3' = atom_pos nuc_O3' v in
                     pt_dist p o3'
  in
      if v.id = 33 then
        (dist 34) <= (of_string "3.0")
      else
        true

let
anticodon () = search [] anticodon_domains anticodon_constraint

(* Define pseudoknot problem -- Science 253:1255 Figure 4a and 4b *)

let
pseudoknot_domains
  = [
     reference rA  23;
     wc_dumas  rU   8 23;
     helix3'   rG  22 23;
     wc_dumas  rC   9 22;
     helix3'   rG  21 22;
     wc_dumas  rC  10 21;
     helix3'   rC  20 21;
     wc_dumas  rG  11 20;
     helix3'   rU' 19 20; (* <-.               *)
     wc_dumas  rA  12 19; (*   | Distance      *)
(*                             | Constraint    *)
(*  Helix 1                    | (of_string "4.0") Angstroms *)
     helix3'   rC   3 19; (*   |               *)
     wc_dumas  rG  13  3; (*   |               *)
     helix3'   rC   2  3; (*   |               *)
     wc_dumas  rG  14  2; (*   |               *)
     helix3'   rC   1  2; (*   |               *)
     wc_dumas  rG' 15  1; (*   |               *)
(*                             |               *)
(*  L2 LOOP                    |               *)
     p_o3'     rUs 16 15; (*   |               *)
     p_o3'     rCs 17 16; (*   |               *)
     p_o3'     rAs 18 17; (* <-'               *)
(*                                             *)
(*  L1 LOOP                                    *)
     helix3'   rU   7  8; (* <-.               *)
     p_o3'     rCs  4  3; (*   | Constraint    *)
     stacked5' rU   5  4; (*   | (of_string "4.5") Angstroms *)
     stacked5' rC   6  5  (* <-'               *)
    ]

(* Pseudoknot constraint *)

let
pseudoknot_constraint v partial_inst =
    let rec dist j =
        let p = atom_pos nuc_P (get_var j partial_inst) in
        let o3' = atom_pos nuc_O3' v in
        pt_dist p o3'
    in
      if v.id = 18 then
        (dist 19) <= (of_string "4.0")
      else if v.id = 6 then
        (dist 7) <= (of_string "4.5")
      else
        true

let
pseudoknot () = search [] pseudoknot_domains pseudoknot_constraint

(* -- TESTING ---------------------------------------------------------------*)

let list_of_atoms = function
  (N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,
   A (n6,n7,n9,c8,h2,h61,h62,h8)))
  -> [|p;o1p;o2p;o5';c5';h5';h5'';c4';h4';o4';c1';h1';c2';h2'';o2';h2';c3';
     h3';o3';n1;n3;c2;c4;c5;c6;n6;n7;n9;c8;h2;h61;h62;h8|]

| (N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,
   C (n4,o2,h41,h42,h5,h6)))
  -> [|p;o1p;o2p;o5';c5';h5';h5'';c4';h4';o4';c1';h1';c2';h2'';o2';h2';c3';
     h3';o3';n1;n3;c2;c4;c5;c6;n4;o2;h41;h42;h5;h6|]

| (N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,
   G (n2,n7,n9,c8,o6,h1,h21,h22,h8)))
  -> [|p;o1p;o2p;o5';c5';h5';h5'';c4';h4';o4';c1';h1';c2';h2'';o2';h2';c3';
     h3';o3';n1;n3;c2;c4;c5;c6;n2;n7;n9;c8;o6;h1;h21;h22;h8|]

| (N(dgf_base_tfo,p_o3'_275_tfo,p_o3'_180_tfo,p_o3'_60_tfo,
   p,o1p,o2p,o5',c5',h5',h5'',c4',h4',o4',c1',h1',c2',h2'',o2',h2',
   c3',h3',o3',n1,n3,c2,c4,c5,c6,
   U (o2,o4,h3,h5,h6)))
  -> [|p;o1p;o2p;o5';c5';h5';h5'';c4';h4';o4';c1';h1';c2';h2'';o2';h2';c3';
     h3';o3';n1;n3;c2;c4;c5;c6;o2;o4;h3;h5;h6|]

let maximum = function
  | x::xs ->
     let rec iter m = function
       [] -> m
     | (a::b) -> iter (if a > m then a else m) b
     in
       iter x xs
  | _ -> assert false

let
var_most_distant_atom v =
  let atoms = list_of_atoms v.n in
  let max_dist = ref (of_string "0.0") in
  for i = 0 to pred (Array.length atoms) do
    let p = atoms.(i) in
    let distance =
      let pos = absolute_pos v p
      in sqrt ((pos.x *. pos.x) +. (pos.y *. pos.y) +. (pos.z *. pos.z)) in
    if distance > !max_dist then max_dist := distance
  done;
  !max_dist

let
sol_most_distant_atom s = maximum (List.map var_most_distant_atom s)

let
most_distant_atom sols = maximum (List.map sol_most_distant_atom sols)

let run () = most_distant_atom (pseudoknot ())


let () =
  let runs = 80 * Array.length Sys.argv in
  let sum = ref 0.0 and last = ref 0.0 and nsol = ref 0 in
  for _ = 1 to runs do
    let sols = pseudoknot () in
    nsol := List.length sols;
    last := most_distant_atom sols;
    sum := !sum +. !last
  done;
  Printf.printf "runs %d\nsolutions %d\nmost distant atom %s\nsum %s\n" runs !nsol (show !last) (show !sum)
