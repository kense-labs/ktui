from z3 import Not, Solver, sat, unsat


def prove(name, assumptions, result):
    solver = Solver()
    solver.set(timeout=30000)
    solver.add(*assumptions)
    if solver.check() != sat:
        raise RuntimeError(f"{name}: preconditions require a satisfiable witness")
    solver.add(Not(result))
    status = solver.check()
    if status != unsat:
        raise RuntimeError(f"{name}: {status} {solver.reason_unknown() if str(status)=='unknown' else solver.model()}")
    print("proved", name)
