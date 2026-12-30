# Configuration file for the Sphinx documentation builder.
#
# For the full list of built-in configuration values, see the documentation:
# https://www.sphinx-doc.org/en/master/usage/configuration.html

# -- Project information -----------------------------------------------------
# https://www.sphinx-doc.org/en/master/usage/configuration.html#project-information

project = "Where am I"
author = "Claudia Pellegrino <clau@tiqua.de>"
description = "Bind systemd units to network presence, e.g. your home ULA prefix"

# -- General configuration ---------------------------------------------------
# https://www.sphinx-doc.org/en/master/usage/configuration.html#general-configuration

extensions = [
    "myst_parser",
    "sphinx.ext.autodoc",
    "sphinx.ext.napoleon",
]

myst_enable_extensions = [
    "deflist",
]

templates_path = []
exclude_patterns = []

# Man page output

man_pages = [
    (
        "whereami",
        "whereami",
        "list detected network profiles",
        [author],
        1,
    ),
    (
        "monitor-netlink-events",
        "monitor-netlink-events",
        "network presence monitor for systemd units",
        [author],
        1,
    ),
    (
        "whereami-profiles",
        "whereami-profiles",
        "profile configuration format for whereami",
        [author],
        5,
    ),
]

man_show_urls = True
