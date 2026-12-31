"""qmltestrunner for a computer that has the PySide6 wheel but no Qt 6 tools."""

import sys

from PySide6.QtCore import QObject
from PySide6.QtQuickTest import QUICK_TEST_MAIN_WITH_SETUP

sys.exit(QUICK_TEST_MAIN_WITH_SETUP("qml", QObject, ["qml", *sys.argv[1:]]))
