"""bpstidy: Unofficial tidy-data client & CLI untuk Web API BPS."""

from bpstidy.client import BPSAPIError, BPSAuthError, BPSClient
from bpstidy.models import TIDY_COLUMNS, Citation, TableResult

__all__ = [
    "TIDY_COLUMNS",
    "BPSAPIError",
    "BPSAuthError",
    "BPSClient",
    "Citation",
    "TableResult",
]
__version__ = "0.1.1"
