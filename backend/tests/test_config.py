import os
import unittest
from unittest.mock import patch

from app import get_postgres_uri


class TestDatenbankAdresse(unittest.TestCase):
    def test_ohne_secret_gilt_postgres_uri(self):
        umgebung = {"POSTGRES_URI": "postgresql://test:test@localhost:5432/testdb"}
        with patch.dict(os.environ, umgebung, clear=True):
            self.assertEqual(get_postgres_uri(), umgebung["POSTGRES_URI"])