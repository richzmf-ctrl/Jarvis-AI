import Foundation

/// A safe, offline mathematical expression evaluator.
/// Supports + - * / ^ %, parentheses, unary minus, scientific notation,
/// named variables, physical constants and a whitelist of functions.
/// No code execution: expressions are parsed into an AST and evaluated.
public indirect enum Expr: Equatable, Sendable {
    case number(Double)
    case variable(String)
    case unary(Character, Expr)
    case binary(Character, Expr, Expr)
    case call(String, [Expr])
}

public enum ExpressionError: Error, Equatable, CustomStringConvertible, Sendable {
    case unexpectedCharacter(Character, Int)
    case unexpectedEnd
    case unexpectedToken(String)
    case unknownIdentifier(String)
    case unknownFunction(String)
    case wrongArgumentCount(String, Int)
    case nonFinite

    public var description: String {
        switch self {
        case .unexpectedCharacter(let c, let i): return "Unexpected character '\(c)' at position \(i)"
        case .unexpectedEnd: return "Expression ended unexpectedly"
        case .unexpectedToken(let t): return "Unexpected token '\(t)'"
        case .unknownIdentifier(let s): return "Unknown variable '\(s)'"
        case .unknownFunction(let s): return "Unknown function '\(s)'"
        case .wrongArgumentCount(let f, let n): return "Function '\(f)' does not accept \(n) argument(s)"
        case .nonFinite: return "Result is not a finite number"
        }
    }
}

public struct ExpressionEvaluator: Sendable {

    /// Physical and mathematical constants (SI units, CODATA 2018 exact/recommended values).
    public static let constants: [String: Double] = [
        "pi": Double.pi,
        "tau": 2 * Double.pi,
        "e": M_E,
        "c": 299_792_458.0,            // speed of light, m/s
        "G": 6.67430e-11,              // gravitational constant, m^3 kg^-1 s^-2
        "h": 6.62607015e-34,           // Planck constant, J s
        "hbar": 1.054571817e-34,       // reduced Planck constant, J s
        "kB": 1.380649e-23,            // Boltzmann constant, J/K
        "NA": 6.02214076e23,           // Avogadro constant, 1/mol
        "R": 8.314462618,              // molar gas constant, J/(mol K)
        "qe": 1.602176634e-19,         // elementary charge, C
        "me": 9.1093837015e-31,        // electron mass, kg
        "mp": 1.67262192369e-27,       // proton mass, kg
        "g0": 9.80665,                 // standard gravity, m/s^2
        "eps0": 8.8541878128e-12,      // vacuum permittivity, F/m
        "mu0": 1.25663706212e-6,       // vacuum permeability, N/A^2
        "sigma": 5.670374419e-8,       // Stefan-Boltzmann constant, W m^-2 K^-4
        "au": 1.495978707e11,          // astronomical unit, m
        "ly": 9.4607304725808e15,      // light-year, m
        "Msun": 1.98847e30,            // solar mass, kg
        "Mearth": 5.9722e24,           // Earth mass, kg
        "Rearth": 6.371e6,             // mean Earth radius, m
        "atm": 101_325.0               // standard atmosphere, Pa
    ]

    public static let functionNames: Set<String> = [
        "sin", "cos", "tan", "asin", "acos", "atan", "atan2", "sinh", "cosh", "tanh",
        "sqrt", "cbrt", "abs", "ln", "log", "log10", "log2", "exp", "floor", "ceil",
        "round", "min", "max", "pow", "hypot", "deg", "rad", "sign"
    ]

    public init() {}

    // MARK: Public API

    public static func parse(_ text: String) throws -> Expr {
        var parser = Parser(tokens: try tokenize(text))
        let expr = try parser.parseExpression()
        if let t = parser.peek() { throw ExpressionError.unexpectedToken(t.text) }
        return expr
    }

    public static func evaluate(_ text: String, variables: [String: Double] = [:]) throws -> Double {
        try evaluate(parse(text), variables: variables)
    }

    public static func evaluate(_ expr: Expr, variables: [String: Double] = [:]) throws -> Double {
        let v = try eval(expr, variables)
        guard v.isFinite else { throw ExpressionError.nonFinite }
        return v
    }

    /// Identifiers referenced by an expression (excluding functions).
    public static func identifiers(in expr: Expr) -> Set<String> {
        switch expr {
        case .number: return []
        case .variable(let n): return [n]
        case .unary(_, let e): return identifiers(in: e)
        case .binary(_, let a, let b): return identifiers(in: a).union(identifiers(in: b))
        case .call(_, let args): return args.reduce(into: Set<String>()) { $0.formUnion(identifiers(in: $1)) }
        }
    }

    /// Validates that an expression only references known variables, constants and functions.
    public static func validate(_ text: String, allowedVariables: Set<String>) throws {
        let expr = try parse(text)
        for id in identifiers(in: expr) where !allowedVariables.contains(id) && constants[id] == nil {
            throw ExpressionError.unknownIdentifier(id)
        }
        try checkFunctions(expr)
    }

    private static func checkFunctions(_ expr: Expr) throws {
        switch expr {
        case .number, .variable: return
        case .unary(_, let e): try checkFunctions(e)
        case .binary(_, let a, let b): try checkFunctions(a); try checkFunctions(b)
        case .call(let n, let args):
            guard functionNames.contains(n) else { throw ExpressionError.unknownFunction(n) }
            for a in args { try checkFunctions(a) }
        }
    }

    /// Formats a number for display with sensible precision.
    public static func format(_ v: Double, significant: Int = 6) -> String {
        if v == 0 { return "0" }
        let a = abs(v)
        if a >= 1e-4 && a < 1e9 {
            let s = String(format: "%.\(significant)g", v)
            return s
        }
        return String(format: "%.\(max(1, significant - 1))e", v)
    }

    // MARK: Tokenizer

    struct Token: Equatable {
        enum Kind { case number, ident, op, lparen, rparen, comma }
        let kind: Kind
        let text: String
        var value: Double = 0
    }

    static func tokenize(_ s: String) throws -> [Token] {
        var tokens: [Token] = []
        let chars = Array(s.replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "**", with: "^"))
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace { i += 1; continue }
            if c.isNumber || (c == "." && i + 1 < chars.count && chars[i + 1].isNumber) {
                var j = i
                while j < chars.count, chars[j].isNumber || chars[j] == "." { j += 1 }
                if j < chars.count, chars[j] == "e" || chars[j] == "E" {
                    var k = j + 1
                    if k < chars.count, chars[k] == "+" || chars[k] == "-" { k += 1 }
                    if k < chars.count, chars[k].isNumber {
                        while k < chars.count, chars[k].isNumber { k += 1 }
                        j = k
                    }
                }
                let text = String(chars[i..<j])
                guard let v = Double(text) else { throw ExpressionError.unexpectedToken(text) }
                tokens.append(Token(kind: .number, text: text, value: v))
                i = j
                continue
            }
            if c.isLetter || c == "_" {
                var j = i
                while j < chars.count, chars[j].isLetter || chars[j].isNumber || chars[j] == "_" { j += 1 }
                tokens.append(Token(kind: .ident, text: String(chars[i..<j])))
                i = j
                continue
            }
            switch c {
            case "+", "-", "*", "/", "^", "%": tokens.append(Token(kind: .op, text: String(c)))
            case "(": tokens.append(Token(kind: .lparen, text: "("))
            case ")": tokens.append(Token(kind: .rparen, text: ")"))
            case ",": tokens.append(Token(kind: .comma, text: ","))
            default: throw ExpressionError.unexpectedCharacter(c, i)
            }
            i += 1
        }
        return tokens
    }

    // MARK: Parser (recursive descent)

    struct Parser {
        let tokens: [Token]
        var pos = 0

        func peek() -> Token? { pos < tokens.count ? tokens[pos] : nil }
        mutating func next() throws -> Token {
            guard pos < tokens.count else { throw ExpressionError.unexpectedEnd }
            defer { pos += 1 }
            return tokens[pos]
        }

        // expression := term (('+'|'-') term)*
        mutating func parseExpression() throws -> Expr {
            var lhs = try parseTerm()
            while let t = peek(), t.kind == .op, t.text == "+" || t.text == "-" {
                pos += 1
                let rhs = try parseTerm()
                lhs = .binary(Character(t.text), lhs, rhs)
            }
            return lhs
        }

        // term := unary (('*'|'/'|'%') unary)*
        mutating func parseTerm() throws -> Expr {
            var lhs = try parseUnary()
            while let t = peek(), t.kind == .op, t.text == "*" || t.text == "/" || t.text == "%" {
                pos += 1
                let rhs = try parseUnary()
                lhs = .binary(Character(t.text), lhs, rhs)
            }
            return lhs
        }

        // unary := ('-'|'+') unary | power
        mutating func parseUnary() throws -> Expr {
            if let t = peek(), t.kind == .op, t.text == "-" || t.text == "+" {
                pos += 1
                let e = try parseUnary()
                return t.text == "-" ? .unary("-", e) : e
            }
            return try parsePower()
        }

        // power := primary ('^' unary)?   (right associative)
        mutating func parsePower() throws -> Expr {
            let base = try parsePrimary()
            if let t = peek(), t.kind == .op, t.text == "^" {
                pos += 1
                let exp = try parseUnary()
                return .binary("^", base, exp)
            }
            return base
        }

        mutating func parsePrimary() throws -> Expr {
            let t = try next()
            switch t.kind {
            case .number: return .number(t.value)
            case .ident:
                if let p = peek(), p.kind == .lparen {
                    pos += 1
                    var args: [Expr] = []
                    if let r = peek(), r.kind == .rparen {
                        pos += 1
                        return .call(t.text, args)
                    }
                    while true {
                        args.append(try parseExpression())
                        let sep = try next()
                        if sep.kind == .comma { continue }
                        if sep.kind == .rparen { break }
                        throw ExpressionError.unexpectedToken(sep.text)
                    }
                    return .call(t.text, args)
                }
                return .variable(t.text)
            case .lparen:
                let e = try parseExpression()
                let r = try next()
                guard r.kind == .rparen else { throw ExpressionError.unexpectedToken(r.text) }
                return e
            default:
                throw ExpressionError.unexpectedToken(t.text)
            }
        }
    }

    // MARK: Evaluation

    static func eval(_ e: Expr, _ vars: [String: Double]) throws -> Double {
        switch e {
        case .number(let v): return v
        case .variable(let n):
            if let v = vars[n] { return v }
            if let v = constants[n] { return v }
            throw ExpressionError.unknownIdentifier(n)
        case .unary(_, let x): return -(try eval(x, vars))
        case .binary(let op, let a, let b):
            let l = try eval(a, vars), r = try eval(b, vars)
            switch op {
            case "+": return l + r
            case "-": return l - r
            case "*": return l * r
            case "/": return l / r
            case "%": return l.truncatingRemainder(dividingBy: r)
            case "^": return Foundation.pow(l, r)
            default: throw ExpressionError.unexpectedToken(String(op))
            }
        case .call(let name, let argExprs):
            let a = try argExprs.map { try eval($0, vars) }
            func need(_ n: Int) throws { if a.count != n { throw ExpressionError.wrongArgumentCount(name, a.count) } }
            switch name {
            case "sin": try need(1); return Foundation.sin(a[0])
            case "cos": try need(1); return Foundation.cos(a[0])
            case "tan": try need(1); return Foundation.tan(a[0])
            case "asin": try need(1); return Foundation.asin(a[0])
            case "acos": try need(1); return Foundation.acos(a[0])
            case "atan": try need(1); return Foundation.atan(a[0])
            case "atan2": try need(2); return Foundation.atan2(a[0], a[1])
            case "sinh": try need(1); return Foundation.sinh(a[0])
            case "cosh": try need(1); return Foundation.cosh(a[0])
            case "tanh": try need(1); return Foundation.tanh(a[0])
            case "sqrt": try need(1); return a[0].squareRoot()
            case "cbrt": try need(1); return Foundation.cbrt(a[0])
            case "abs": try need(1); return Swift.abs(a[0])
            case "ln": try need(1); return Foundation.log(a[0])
            case "log":
                if a.count == 2 { return Foundation.log(a[0]) / Foundation.log(a[1]) }
                try need(1); return Foundation.log10(a[0])
            case "log10": try need(1); return Foundation.log10(a[0])
            case "log2": try need(1); return Foundation.log2(a[0])
            case "exp": try need(1); return Foundation.exp(a[0])
            case "floor": try need(1); return a[0].rounded(.down)
            case "ceil": try need(1); return a[0].rounded(.up)
            case "round": try need(1); return a[0].rounded()
            case "sign": try need(1); return a[0] > 0 ? 1 : (a[0] < 0 ? -1 : 0)
            case "min": guard !a.isEmpty else { throw ExpressionError.wrongArgumentCount(name, 0) }; return a.min()!
            case "max": guard !a.isEmpty else { throw ExpressionError.wrongArgumentCount(name, 0) }; return a.max()!
            case "pow": try need(2); return Foundation.pow(a[0], a[1])
            case "hypot": try need(2); return Foundation.hypot(a[0], a[1])
            case "deg": try need(1); return a[0] * 180 / Double.pi
            case "rad": try need(1); return a[0] * Double.pi / 180
            default: throw ExpressionError.unknownFunction(name)
            }
        }
    }
}

/// Finds `[[calc: expression]]` markers in generated text, evaluates them with the
/// offline evaluator, and annotates each with the verified value or an error.
public enum CalculationVerifier {
    public struct Result: Equatable, Sendable {
        public let expression: String
        public let value: Double?
        public let error: String?
    }

    public static func verify(_ text: String) -> (annotated: String, results: [Result]) {
        var results: [Result] = []
        var output = ""
        var rest = Substring(text)
        while let start = rest.range(of: "[[calc:") {
            output += rest[..<start.lowerBound]
            guard let end = rest[start.upperBound...].range(of: "]]") else {
                output += rest[start.lowerBound...]
                rest = ""
                break
            }
            var expr = String(rest[start.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespaces)
            // Allow "expr = claimed" form; verify left side.
            var claimed: String? = nil
            if let eq = expr.firstIndex(of: "=") {
                claimed = String(expr[expr.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
                expr = String(expr[..<eq]).trimmingCharacters(in: .whitespaces)
            }
            do {
                let v = try ExpressionEvaluator.evaluate(expr)
                results.append(Result(expression: expr, value: v, error: nil))
                var note = "\(expr) = \(ExpressionEvaluator.format(v)) [verified offline]"
                if let claimed, let cv = Double(claimed), abs(cv - v) > max(1e-9, abs(v) * 1e-3) {
                    note += " (model claimed \(claimed) — MISMATCH)"
                }
                output += "⟦\(note)⟧"
            } catch {
                results.append(Result(expression: expr, value: nil, error: "\(error)"))
                output += "⟦\(expr) — could not verify: \(error)⟧"
            }
            rest = rest[end.upperBound...]
        }
        output += rest
        return (output, results)
    }
}
