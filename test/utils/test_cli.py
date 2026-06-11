import subprocess
import sys

import pytest
from typer.testing import CliRunner

from rdagent.app.cli import app


@pytest.mark.offline
def test_cli_help_does_not_import_scenario_modules():
    result = CliRunner().invoke(app, ["--help"])

    assert result.exit_code == 0
    assert "health_check" in result.stdout
    assert "rdagent.app.data_science.loop" not in sys.modules


@pytest.mark.offline
def test_port_health_check_does_not_import_litellm():
    result = subprocess.run(
        [
            sys.executable,
            "-c",
            (
                "import sys; "
                "from typer.testing import CliRunner; "
                "from rdagent.app.cli import app; "
                "result = CliRunner().invoke(app, ['health_check', '--no-check-env', '--no-check-docker']); "
                "assert result.exit_code == 0, result.output; "
                "assert 'litellm' not in sys.modules"
            ),
        ],
        check=False,
        capture_output=True,
        text=True,
    )

    assert result.returncode == 0, result.stderr
