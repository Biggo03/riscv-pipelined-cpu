#!/usr/bin/env python3

import argparse
import yaml
import subprocess
import os
import logging
import re
import sys
from pathlib import Path
from ordered_set import OrderedSet

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from rtl_sources import dependency_paths

PROJECT_DIR = Path(__file__).resolve().parents[2]

def parse_args():
    parser = argparse.ArgumentParser(
        description="Run regressions, test groups, or individual tests."
    )

    parser.add_argument(
        "-r", "--regressions",
        nargs="+",
        default=[],
        help="list of regressions to run"
    )

    parser.add_argument(
        "-t", "--tests",
        nargs="+",
        default=[],
        help="list of tests to run"
    )

    parser.add_argument(
        "-D", "--defines",
        nargs="+",
        default=[],
        help="list of additional defines to apply to test"
    )

    # Optional argument: output directory
    parser.add_argument(
        "-o", "--output_dir",
        type=str,
        default="../../sim_results",
        help="Directory to write test outputs (default: ../../sim_results)"
    )

    parser.add_argument(
        "-l", "--list_tests",
        action="store_true",
        help="Lists all currently supported tests, then exits the program"
    )

    return parser.parse_args()

def setup_logger(log_name, log_file_path, level=logging.INFO):
    """
    Creates and returns a logger with console and file output.

    Args:
        log_name: Unique name for the logger (e.g., "test", "alu_tb").
        log_file_path: Path to the log file to write to.
        level: Logging level (default: logging.INFO)

    Returns:
        A configured logging.Logger object.
    """
    logger = logging.getLogger(log_name)
    logger.setLevel(level)

    # Prevent duplicate handlers if the logger is called multiple times
    if logger.hasHandlers():
        return logger

    # Ensure log directory exists
    Path(log_file_path).parent.mkdir(parents=True, exist_ok=True)

    # File handler
    file_handler = logging.FileHandler(log_file_path, mode='w')
    file_handler.setFormatter(logging.Formatter(
        "%(asctime)s [%(levelname)s] %(message)s"
    ))

    # Console handler
    console_handler = logging.StreamHandler()
    console_handler.setFormatter(logging.Formatter(
        "[%(levelname)s] %(message)s"
    ))

    logger.addHandler(file_handler)
    logger.addHandler(console_handler)

    return logger

def load_yaml(yaml_path):
    try:
        with open(yaml_path, "r") as f:
            yaml_data = yaml.safe_load(f)
    except FileNotFoundError:
        print(f"Error: File not found at {yaml_path}")
        yaml_data = None
    except yaml.YAMLError as e:
        print(f"Error parsing YAML: {e}")
        yaml_data = None

    return yaml_data

def list_tests(test_catalog):
    asm_tests = {}
    c_tests = {}
    unit_tests = {}

    for test_name, test_info in test_catalog["tests"].items():
        if ("asm" in test_info["tags"]):
            asm_tests[test_name] = test_info
        elif ("c_program" in test_info["tags"]):
            c_tests[test_name] = test_info
        elif ("unit" in test_info["tags"]):
            unit_tests[test_name] = test_info

    print("="*40)
    print("=UNIT TESTS")
    print("="*40)
    for test in unit_tests.keys():
        print(test)

    print("="*40)
    print("=ASM TESTS")
    print("="*40)
    for test in asm_tests.keys():
        print(test)

    print("="*40)
    print("=C TESTS")
    print("="*40)
    for test in c_tests.keys():
        print(test)

    return

def select_active_tests(regressions, tests, test_catalog):
    """
    Gets all test information related to recieved tests

    Args:
        regressions: List of regressions to run
        tests: List of individual tests to run
        test_catalog: Dict containing test information

    Returns:
        active_test_info: dict containing info for tests that are to be run
    """
    test_logger = logging.getLogger("test_logger")

    tests = OrderedSet(tests)
    active_test_info = {}
    for regression in regressions:
        try:
            for test in test_catalog["regressions"][regression]:
                tests.add(test)
        except:
            test_logger.warning(f"unable to find regression: {regression}")

    for test in tests:
        try:
            active_test_info[test] = test_catalog["tests"][test]
        except Exception as e:
            test_logger.warning(f"Unable to find test: {test} in test list")

    test_logger.info(f"running tests: {', '.join(tests)}")

    return active_test_info

def setup_paths(test_name, tb_file, top_out_dir):

    dir_paths = {}

    dir_paths["proj_dir"]        = PROJECT_DIR
    dir_paths["rtl_dir"]         = dir_paths["proj_dir"] / "rtl"
    dir_paths["include_dir"]     = dir_paths["proj_dir"] / "common" / "includes"
    dir_paths["filelist_dir"]    = dir_paths["proj_dir"] / "filelists"
    dir_paths["tb_path"]         = dir_paths["proj_dir"] / "tb" / tb_file
    dir_paths["tb_include_dir"]  = dir_paths["proj_dir"].joinpath("tb", "common")
    dir_paths["common_tb"]       = dir_paths["proj_dir"].joinpath("tb", "common")
    dir_paths["hex_path"]        = dir_paths["proj_dir"] / "sw" / "build"
    dir_paths["tb_top"]          = os.path.dirname(dir_paths["tb_path"])

    dir_paths["test_out_dir"]    = top_out_dir / test_name

    os.makedirs(dir_paths["test_out_dir"], exist_ok=True)
    os.makedirs(dir_paths["filelist_dir"], exist_ok=True)
    subprocess.run(f"rm -rf {dir_paths['test_out_dir']}/*", shell=True)

    return dir_paths

def load_configuration_macros(path):
    # Value-bearing defines can carry an allowed-values comment on the next line.
    pattern = (
        r"^[ \t]*`define[ \t]+(\w+)[ \t]+(\S[^\n]*)"
        r"(?:\n[ \t]*//[ \t]*Allowed values:[ \t]*([^\n]+))?"
    )
    return {
        name: (default.strip(), [value.strip() for value in allowed.split(",")] if allowed else [])
        for name, default, allowed in re.findall(pattern, path.read_text(), re.MULTILINE)
    }


def resolve_defines(configuration, catalog_defines, cli_defines):
    overrides = {}
    for define in [*catalog_defines, *cli_defines]:
        name, separator, value = define.partition("=")
        overrides[name] = value if separator else None

    effective = {name: default for name, (default, _) in configuration.items()}
    effective.update(overrides)
    for name, (_, allowed_values) in configuration.items():
        if not allowed_values:
            continue

        value = effective[name]
        if value not in allowed_values:
            raise ValueError(f"Invalid {name} {value!r}. Use {', '.join(allowed_values)}")

    # The RTL header supplies defaults for macros with no explicit override.
    return overrides, effective


def find_program_dir(build_dir, test_name):
    # Resolve once so the instruction, data and backing memory images stay together.
    candidates = [build_dir / suite / test_name for suite in ("asm", "c", "benchmarks")]
    matches = [path for path in candidates if path.is_dir()]
    if len(matches) > 1:
        raise ValueError(f"Ambiguous program {test_name!r}: {', '.join(map(str, matches))}")
    return matches[0] if matches else None


def set_program_image_defines(test_name, test_info, dir_paths, defines, effective):
    tags = test_info["tags"]
    system_test = "system" in tags
    program_dir = find_program_dir(dir_paths["hex_path"], test_name) if system_test else None
    images = {
        "INSTR_HEX_FILE": (f"{test_name}.text.hex", True),
        "DATA_HEX_FILE": (f"{test_name}.data.hex", "c_program" in tags),
    }
    build_cmd = "make -C sw"
    if system_test and "NO_ICACHE" not in defines and "MAIN_MEM_HEX" not in defines:
        width = effective.get("MEM_DATA_W")
        if width is None:
            raise ValueError("MEM_DATA_W needs a value in configuration_macros.sv or a define")
        images["MAIN_MEM_HEX"] = (f"{test_name}.main_mem.{width}.hex", True)
        build_cmd += f" MEM_DATA_WIDTHS={width}"
    elif "MAIN_MEM_HEX" in defines:
        images["MAIN_MEM_HEX"] = (None, True)

    for macro, (filename, required) in images.items():
        if macro in defines:
            override = (defines[macro] or "").removeprefix('"').removesuffix('"')
            image = (dir_paths["proj_dir"] / override).resolve()
            if not image.is_file():
                raise ValueError(f"{macro} must name an existing file, got {override!r} ({image})")
        elif system_test:
            if program_dir is None or not (program_dir / filename).is_file():
                if required:
                    raise ValueError(f"Missing {filename} under {program_dir or dir_paths['hex_path']}. "
                                     f"Build it with {build_cmd}")
                continue
            image = program_dir / filename
        else:
            continue

        if macro == "INSTR_HEX_FILE" and "COREMARK_REPORT" in defines:
            if not Path(f"{image}.report_addr").is_file():
                raise ValueError(f"Missing {image}.report_addr. Build it with {build_cmd}")
        defines[macro] = f'"{image.resolve()}"'


def gen_run_cmd(test_name, test_info, dir_paths, cli_defines, configuration):
    defines, effective = resolve_defines(configuration, test_info["defines"], cli_defines)
    set_program_image_defines(test_name, test_info, dir_paths, defines, effective)

    if ("c_program" in test_info["tags"]):
        defines.setdefault("C_PROGRAM", None)

    # -- Included directories ---
    inc_dirs = [
        str(dir_paths["include_dir"]),
        str(dir_paths["tb_include_dir"])
    ]

    if ("system" in test_info["tags"]):
        inc_dirs.append(f"{dir_paths['tb_top']}/tasks")
        inc_dirs.append(f"{dir_paths['tb_top']}/monitors")

    # -- Module Libraries ---
    module_libs = [dir_paths["common_tb"]]

    if ("system" in test_info["tags"]):
        module_libs.append(dir_paths['tb_top'])
        module_libs.append(f"{dir_paths['tb_top']}/monitors")
    # --- Source files ---
    src_files = [dir_paths["tb_path"]]


    # --- Defines ---
    defines.setdefault("DEBUG_BUILD", None)
    defines.setdefault("DUMP_FILE", f'"{dir_paths["test_out_dir"]}/{test_name}.vcd"')
    defines.setdefault("DUMP_PATH", f'"{dir_paths["test_out_dir"]}"')

    # --- Flags ---
    iverilog_flags = [
        "-g2012",
        "-Wall",
        "-Wextra",
        "-Wimplicit",
        "-Wno-timescale",
        "-Wno-fatal",
        "-Winfloop",
        "-Wportbind",
        "-Wmultidriver",
        "-Wwidth",
        "-Wselect-range",
        "-Wcaseincomplete",
        "-Wno-sensitivity-entire",
        "-Wno-sensitivity-incomplete",
        "-Wno-sensitivity-complete",
        "-pfileline=1",
        "-Ttyp",
    ]

    # --- File list ---
    module_paths = dependency_paths(dir_paths["rtl_dir"], dir_paths["tb_path"])
    if ("system" in test_info["tags"]):
        filelist = dir_paths["filelist_dir"] / "top.f"
    else:
        filelist = dir_paths["filelist_dir"] / f"{test_name}.f"
    with open (filelist, "w") as f:
        f.write("\n".join(map(str, module_paths)) + "\n")

    # --- Create command ---
    run_cmd = ["iverilog"]
    run_cmd.extend(iverilog_flags)

    for inc_dir in inc_dirs:
        run_cmd.extend(["-I", inc_dir])

    for module_lib in module_libs:
        run_cmd.extend(["-y", module_lib])
        run_cmd.extend(["-Y", ".sv"])

    for name, value in defines.items():
        run_cmd.extend(["-D", name if value is None else f"{name}={value}"])

    run_cmd.extend(["-f", filelist])

    for src in src_files:
        run_cmd.append(src)

    run_cmd.extend(["-o", f"{dir_paths['test_out_dir']}/{test_name}.vvp"])

    # Ensure everything is of proper type
    for i in range(len(run_cmd)):
        run_cmd[i] = str(run_cmd[i])

    return run_cmd

def run_test(test_name, test_info, defines, top_out_dir, result_info, configuration):
    """
    Runs a specific testbench using Icarus Verilog

    Args:
        test_name: Name of the test
        tb_file: Name of the testbench file
        test_out_dir: Where the outputs of the test are placed
    """
    test_logger = logging.getLogger("test_logger")

    if ("system" in test_info["tags"]):
        tb_file = f"system_test/{test_info['tb']}"
    else:
        tb_file = f"module_tests/{test_info['tb']}"

    dir_paths = setup_paths(test_name, tb_file, top_out_dir)
    log_path = dir_paths["test_out_dir"] / f"{test_name}.log"
    try:
        run_cmd = gen_run_cmd(test_name, test_info, dir_paths, defines, configuration)
    except ValueError as error:
        log_path.write_text(f"{error}\n")
        result_info["FAILED_TESTS"][test_name] = dir_paths["test_out_dir"]
        test_logger.error(f"{test_name} FAILED: {error}")
        return

    # --- Run compilation and simulation ---
    test_passed = False
    warning_present = False
    with open(log_path, "w") as log_file:
        try:
            log_file.write(f"Compilation command:\n {' '.join(run_cmd)}\n")
            process = subprocess.Popen(run_cmd, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=dir_paths["proj_dir"])
            for line in process.stdout:
                log_file.write(f"{line}\n")
            log_file.write(f"Compilation of {test_name} complete\n")

            process.wait()

            log_file.write(f"Beginning simulation of test: {test_name}...\n")
            process = subprocess.Popen([f"{dir_paths['test_out_dir']}/{test_name}.vvp"], text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=dir_paths["proj_dir"])
            for line in process.stdout:
                log_file.write(f"{line}\n")
                if "TEST PASSED" in line:
                    test_passed = True
                if ("WARNING" in line.upper() and "VCD" not in line.upper()):
                    warning_present = True

            process.wait()
        except:
            test_passed = False

    if (test_passed == True):
        result_info["PASSED_TESTS"][test_name] = dir_paths['test_out_dir']
        test_logger.info(f"{test_name} PASSED")
    else:
        result_info["FAILED_TESTS"][test_name] = dir_paths['test_out_dir']
        test_logger.info(f"{test_name} FAILED")
    if (warning_present == True):
        result_info["WARNING_TESTS"][test_name] = dir_paths['test_out_dir']
        test_logger.info(f"{test_name} CONTAINS WARNINGS")

    return

def run_all_tests(active_test_info, defines, top_out_dir, result_info):

    os.makedirs(top_out_dir, exist_ok=True)
    configuration = load_configuration_macros(PROJECT_DIR / "common/includes/configuration_macros.sv")

    for test_name, test_info in active_test_info.items():
        run_test(test_name, test_info, defines, top_out_dir, result_info, configuration)

def generate_report(result_info, test_logger):
    # Report results
    passed_tests = result_info["PASSED_TESTS"]
    failed_tests = result_info["FAILED_TESTS"]
    warning_tests = result_info["WARNING_TESTS"]

    if (len(passed_tests) != 0):
        test_logger.info("====================PASSED TESTS ====================")
        for test in passed_tests.keys():
            test_logger.info(f"{test}: {passed_tests[test]}")
    else:
        test_logger.info("==================== NO TESTS PASS====================")

    if (len(failed_tests) != 0):
        test_logger.info("====================FAILED TESTS ====================")
        for test in failed_tests.keys():
            test_logger.info(f"{test}: {failed_tests[test]}")
    else:
        test_logger.info("==================== NO TESTS FAILED ====================")

    if (len(warning_tests) != 0):
        test_logger.info("==================== TESTS WITH WARNINGS ====================")
        for test in warning_tests.keys():
            test_logger.info(f"{test}: {warning_tests[test]}")

    test_logger.info(f"==================== SUMMARY ====================")
    test_logger.info(f"Total PASSED tests: {len(passed_tests)}")
    test_logger.info(f"Total FAILED tests: {len(failed_tests)}")

def main():
    args = parse_args()
    test_logger = setup_logger("test_logger", f"{args.output_dir}/test_run.log")
    test_catalog = load_yaml("test_catalog.yml")

    if (args.list_tests):
        list_tests(test_catalog)
        return
    elif (args.regressions == [] and args.tests == []):
        test_logger.error("No regressions or tests provided")
        return

    active_test_info = select_active_tests(args.regressions, args.tests, test_catalog)

    top_out_dir = Path(os.path.abspath(args.output_dir))
    result_info = {"PASSED_TESTS": {}, "FAILED_TESTS": {}, "WARNING_TESTS": {}}

    run_all_tests(active_test_info, args.defines, top_out_dir, result_info)
    generate_report(result_info, test_logger)

if __name__ == "__main__":
    main()
