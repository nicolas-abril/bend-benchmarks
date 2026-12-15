(* Origin: OCamlPro/operf-micro @ 037f56c4935636d2f68c335f6153426c95400e64,
   share/operf-micro/benchmarks/kb/equations.mli; copied unchanged apart from this header.
   Licence: the Q Public License 1.0, INRIA's (LICENSES/ocaml-QPL-1.0; its own header below) *)

(***********************************************************************)
(*                                                                     *)
(*                                OCaml                                *)
(*                                                                     *)
(*            Xavier Leroy, projet Cristal, INRIA Rocquencourt         *)
(*                                                                     *)
(*  Copyright 1996 Institut National de Recherche en Informatique et   *)
(*  en Automatique.  All rights reserved.  This file is distributed    *)
(*  under the terms of the Q Public License version 1.0.               *)
(*                                                                     *)
(***********************************************************************)

open Terms

type rule =
  { number: int;
    numvars: int;
    lhs: term;
    rhs: term }

val mk_rule: int -> term -> term -> rule
val check_rules: rule list -> int
val pretty_rule: Buffer.t -> rule -> unit
val pretty_rules: Buffer.t -> rule list -> unit
val reduce: term -> term -> term -> term
val reducible: term -> term -> bool
val mreduce: rule list -> term -> term
val mrewrite1: rule list -> term -> term
val mrewrite1_sons: rule list -> term list -> term list
val mrewrite_all: rule list -> term -> term
