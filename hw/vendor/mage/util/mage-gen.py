#!/usr/bin/env python3

# Copyright 2020 ETH Zurich and University of Bologna.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

# Simplified version of occamygen.py https://github.com/pulp-platform/snitch/blob/master/util/occamygen.py

import argparse
import hjson
import pathlib
import sys
import re
from jsonref import JsonRef
from mako.template import Template

# Compile a regex to trim trailing whitespaces on lines.
re_trailws = re.compile(r'[ \t\r]+$', re.MULTILINE)


def string2int(hex_json_string):
    return (hex_json_string.split('x')[1]).split(',')[0]


def write_template(tpl_path, outdir, outfile, **kwargs):
    if tpl_path:
        tpl_path = pathlib.Path(tpl_path).absolute()
        if tpl_path.exists():
            tpl = Template(filename=str(tpl_path))
            if outfile is None:
                filename = outdir / tpl_path.with_suffix("").name
            else:
                filename = outfile
            with open(filename, "w") as file:
                code = tpl.render_unicode(**kwargs)
                code = re_trailws.sub("", code)
                file.write(code)
        else:
            raise FileNotFoundError


def main():
    parser = argparse.ArgumentParser(prog="mage-gen")

    parser.add_argument("--config",
                        metavar="file",
                        type=str,
                        required=False,
                        help="X-Heep general configuration")

    parser.add_argument("--outdir",
                        "-of",
                        type=pathlib.Path,
                        required=True,
                        help="Target directory.")

    parser.add_argument("--outfile",
                        "-o",
                        type=pathlib.Path,
                        required=False,
                        help="Target filename, if omitted the template basename is taken.")

    parser.add_argument("--num_words",
                        metavar="",
                        nargs='?',
                        default="1024",
                        help="")

    parser.add_argument("--pkg-sv",
                        metavar="PKG_SV",
                        help="Name of top-level package file (output)")

    parser.add_argument("--tpl-sv",
                        metavar="TPL_SV",
                        help="Name of SystemVerilog template for your module (output)")

    parser.add_argument(
        "--mage_cfg",
        "-c",
        metavar="FILE",
        type=argparse.FileType("r"),
        required=True,
        help="Configuration file in HJSON format",
    )

    args = parser.parse_args()

    if not args.outdir.is_dir():
        exit("Out directory is not a valid path.")

    outdir = args.outdir
    outdir.mkdir(parents=True, exist_ok=True)
    outfile = args.outfile

    # Read HJSON configuration file
    with args.mage_cfg as f:
        try:
            cfg = hjson.load(f, use_decimal=True)
            cfg = JsonRef.replace_refs(cfg)
        except ValueError as exc:
            raise SystemExit(sys.exc_info()[1]) from exc

    dae_params = cfg.get('dae_params', {})

    kwargs = {
        "dae_cgra"             : cfg.get('dae_cgra', 1),
        "format_full"          : cfg['format_full'],
        "format_part"          : cfg['format_part'],
        "gemm_computation"     : cfg['gemm_computation'],
        "activation_computation": cfg['activation_computation'],
        "has_delay_pe"         : cfg['has_delay_pe'],

        "n_pea_rows"           : cfg['common_params']['n_pea_rows'],
        "n_pea_cols"           : cfg['common_params']['n_pea_cols'],
        "n_neigh_pe"           : cfg['common_params']['n_neigh_pe'],
        "pattern_neigh_pe"     : cfg['common_params']['pattern_neigh_pe'],
        "kernel_len"           : cfg['common_params']['kernel_len'],

        "n_pe_in_mem"          : dae_params.get('n_pe_in_mem', 0),
        "n_streams"            : dae_params.get('n_streams', 0),
        "pea_in_mem_placement" : dae_params.get('pea_in_mem_placement', []),
        "n_age_per_stream_ds"  : dae_params.get('n_age_per_stream_ds', []),
        "n_age_tot"            : dae_params.get('n_age_tot', 0),
        "n_age_per_stream"     : dae_params.get('n_age_per_stream', 0),
        "num_words"            : dae_params.get('num_words', 1024),
        "acc_pes"              : dae_params.get('acc_pes', []),
    }

    # Normalize config path relative to project root for tracking in software headers
    cfg_file_path = pathlib.Path(args.mage_cfg.name).resolve()
    mage_root = pathlib.Path(__file__).resolve().parent.parent
    proj_root = mage_root.parent.parent
    try:
        rel_to_proj = cfg_file_path.relative_to(proj_root)
        kwargs["mage_cfg_file"] = str(rel_to_proj)
    except ValueError:
        try:
            rel_to_mage = cfg_file_path.relative_to(mage_root)
            kwargs["mage_cfg_file"] = f"ips/Mage-and-Rogue/{rel_to_mage}"
        except ValueError:
            kwargs["mage_cfg_file"] = str(cfg_file_path)

    if args.tpl_sv is not None:
        write_template(args.tpl_sv, outdir, outfile, **kwargs)


if __name__ == "__main__":
    main()
