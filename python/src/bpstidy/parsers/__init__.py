"""Parser tidy untuk dynamic table dan static table Web API BPS."""

from bpstidy.parsers.dynamic import parse_dynamic_table
from bpstidy.parsers.static import parse_static_table

__all__ = ["parse_dynamic_table", "parse_static_table"]
