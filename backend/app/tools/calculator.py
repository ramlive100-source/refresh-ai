import ast
import math
import operator
from typing import Any

from pydantic import BaseModel, Field

from app.tools.base import ControlledTool, ToolContext, ToolResult

_BIN_OPS: dict[type[ast.operator], Any] = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.FloorDiv: operator.floordiv,
    ast.Mod: operator.mod,
    ast.Pow: operator.pow,
}

_UNARY_OPS: dict[type[ast.unaryop], Any] = {
    ast.UAdd: operator.pos,
    ast.USub: operator.neg,
}

_SAFE_FUNCS: dict[str, Any] = {
    "abs": abs,
    "round": round,
    "min": min,
    "max": max,
    "sqrt": math.sqrt,
    "sin": math.sin,
    "cos": math.cos,
    "tan": math.tan,
    "log": math.log,
    "log10": math.log10,
    "exp": math.exp,
    "ceil": math.ceil,
    "floor": math.floor,
}

_SAFE_CONSTS: dict[str, float] = {
    "pi": math.pi,
    "e": math.e,
}


def safe_evaluate_math(expression: str) -> float:
    if len(expression) > 200:
        raise ValueError("Expression too long.")
    tree = ast.parse(expression.strip(), mode="eval")
    return float(_eval_node(tree.body, depth=0))


def _eval_node(node: ast.AST, *, depth: int) -> float | int:
    if depth > 25:
        raise ValueError("Expression nesting depth exceeded.")
    if isinstance(node, ast.Constant) and isinstance(node.value, (int, float)) and not isinstance(node.value, bool):
        return node.value
    if isinstance(node, ast.Name) and node.id in _SAFE_CONSTS:
        return _SAFE_CONSTS[node.id]
    if isinstance(node, ast.UnaryOp) and type(node.op) in _UNARY_OPS:
        return _UNARY_OPS[type(node.op)](_eval_node(node.operand, depth=depth + 1))
    if isinstance(node, ast.BinOp) and type(node.op) in _BIN_OPS:
        left = _eval_node(node.left, depth=depth + 1)
        right = _eval_node(node.right, depth=depth + 1)
        if isinstance(node.op, ast.Pow) and abs(right) > 1000:
            raise ValueError("Exponent exceeds safe bounds.")
        return _BIN_OPS[type(node.op)](left, right)
    if isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id in _SAFE_FUNCS:
        if node.keywords:
            raise ValueError("Keyword arguments are not permitted.")
        args = [_eval_node(arg, depth=depth + 1) for arg in node.args]
        return _SAFE_FUNCS[node.func.id](*args)
    raise ValueError("Unsupported mathematical syntax.")


class CalculatorInput(BaseModel):
    expression: str = Field(..., min_length=1, max_length=200, description="Arithmetic or math expression.")


class CalculatorTool(ControlledTool):
    name = "calculator"
    description = "Safely evaluate arithmetic and standard math functions (no code execution)."
    input_model = CalculatorInput
    permission_policy = "read_only"

    async def execute(self, args: BaseModel, ctx: ToolContext) -> ToolResult:
        assert isinstance(args, CalculatorInput)
        try:
            value = safe_evaluate_math(args.expression)
            return ToolResult(ok=True, data={"expression": args.expression, "result": value})
        except ZeroDivisionError:
            return ToolResult(ok=False, error="Division by zero.")
        except Exception as exc:
            return ToolResult(ok=False, error=str(exc))

