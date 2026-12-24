;;;; jdk.lisp - the declarations of the Java SE API that the framework's sources use
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; javac reads these from the JDK; the generator reads them here: each class with its supertypes, and the members
;;;; the sources name, as Java declarations with no bodies [JAVASE21]. They were written from memory and from the
;;;; descriptors of the classes marked :foreign, then compared (2026-12-24) with the signatures that javac itself has
;;;; for Java SE 21 (--release 21): each of the 322 classes and 1312 members is there with this descriptor, these
;;;; generic types and this static. A supertype that no source needs is not said (MessageDigestSpi,
;;;; AbstractStringBuilder).
;;;;
;;;; A class or a member's name that is not here is refused by name: add it here, with every overload that the class
;;;; has of it. Two faults are not noticed: a wrong declaration (the call written from it names a method that the class
;;;; does not have, or misses a cast), and an overload left out, since another that fits takes its calls
;;;; (append(char[]) would become append(Object)). So an added one is read from the API's pages, not from memory. And
;;;; a method that a source's class overrides with another return type or a type argument is said here too, called or
;;;; not: without it the class gets no bridge (bridge.lisp).

(in-package :dexpar)

(defparameter *jdk* '(
("java.io" "
public class BufferedWriter extends Writer {
    BufferedWriter(java.io.Writer x0);
}
public class ByteArrayInputStream extends InputStream {
    ByteArrayInputStream(byte[] x0);
    ByteArrayInputStream(byte[] x0, int x1, int x2);
}
public class ByteArrayOutputStream extends OutputStream {
    ByteArrayOutputStream();
    int size();
    byte[] toByteArray();
    java.lang.String toString(java.nio.charset.Charset x0);
    void write(int x0);
    void write(byte[] x0, int x1, int x2);
    void writeTo(java.io.OutputStream x0);
}
public interface Closeable extends AutoCloseable {
    void close();
}
public class EOFException extends IOException {
    EOFException(java.lang.String x0);
}
public class File implements Serializable, Comparable<File> {
    static java.lang.String pathSeparator;
    static char separatorChar;
    File(java.io.File x0, java.lang.String x1);
    File(java.lang.String x0);
    File(java.lang.String x0, java.lang.String x1);
    boolean canRead();
    boolean createNewFile();
    boolean delete();
    boolean equals(java.lang.Object x0);
    boolean exists();
    java.io.File getAbsoluteFile();
    java.lang.String getAbsolutePath();
    long getFreeSpace();
    java.lang.String getName();
    java.io.File getParentFile();
    java.lang.String getPath();
    long getTotalSpace();
    long getUsableSpace();
    boolean isDirectory();
    boolean isFile();
    long lastModified();
    long length();
    java.lang.String[] list();
    java.io.File[] listFiles();
    boolean mkdir();
    boolean mkdirs();
    boolean renameTo(java.io.File x0);
    java.nio.file.Path toPath();
    java.net.URI toURI();
    public int compareTo(File f);
    public static final String separator;
}
public final class FileDescriptor {
    void sync();
}
public class FileInputStream extends InputStream {
    FileInputStream(java.io.File x0);
    FileInputStream(java.io.FileDescriptor x0);
    FileInputStream(java.lang.String x0);
    void close();
    java.nio.channels.FileChannel getChannel();
    byte[] readAllBytes();
    public final FileDescriptor getFD();
    public byte[] readAllBytes();
    public int read(byte[] b, int o, int n);
}
public class FileNotFoundException extends IOException {
    FileNotFoundException(java.lang.String x0);
}
public class FileOutputStream extends OutputStream {
    FileOutputStream(java.io.File x0);
    FileOutputStream(java.io.File x0, boolean x1);
    FileOutputStream(java.io.FileDescriptor x0);
    void close();
    java.io.FileDescriptor getFD();
    public final FileDescriptor getFD();
}
public class FilterInputStream extends InputStream {
    FilterInputStream(java.io.InputStream x0);
    protected InputStream in;
}
public class FilterOutputStream extends OutputStream {
    java.io.OutputStream out;
    FilterOutputStream(java.io.OutputStream x0);
}
public interface Flushable {
    void flush();
}
public class IOException extends Exception {
    IOException();
    IOException(java.lang.String x0);
    IOException(java.lang.String x0, java.lang.Throwable x1);
    IOException(java.lang.Throwable x0);
    java.lang.String getMessage();
}
public abstract class InputStream implements Closeable {
    void close();
    public abstract int read();
    public int read(byte[] a);
    public int read(byte[] a, int b, int c);
    byte[] readAllBytes();
    byte[] readNBytes(int x0);
    long transferTo(java.io.OutputStream x0);
    public int available();
    public long skip(long n);
    public void mark(int a);
    public void reset();
    public boolean markSupported();
    public byte[] readAllBytes();
}
public class InterruptedIOException extends IOException {
    InterruptedIOException();
    InterruptedIOException(java.lang.String x0);
}
public abstract class OutputStream implements Closeable, Flushable {
    void close();
    void flush();
    public abstract void write(int a);
    public void write(byte[] a);
    public void write(byte[] a, int b, int c);
}
public class OutputStreamWriter extends Writer {
    OutputStreamWriter(java.io.OutputStream x0, java.nio.charset.Charset x1);
}
public class PrintStream extends FilterOutputStream {
    void print(java.lang.String x0);
    void println(java.lang.String x0);
}
public class PrintWriter extends Writer {
    PrintWriter(java.io.Writer x0);
    void print(java.lang.String x0);
    void println(java.lang.String x0);
}
public class RandomAccessFile implements Closeable {
    RandomAccessFile(java.io.File x0, java.lang.String x1);
    void close();
    java.io.FileDescriptor getFD();
    long length();
    void seek(long x0);
    void setLength(long x0);
    public final FileDescriptor getFD();
}
public abstract class Reader implements Readable, Closeable {
    void close();
    int read();
}
public interface Serializable {
}
public class StringWriter extends Writer {
    StringWriter();
    java.lang.String toString();
}
public class SyncFailedException extends IOException {
}
public class UncheckedIOException extends RuntimeException {
}
public class UnsupportedEncodingException extends IOException {
}
public abstract class Writer implements Appendable, Closeable, Flushable {
    java.io.Writer append(char x0);
    java.io.Writer append(java.lang.CharSequence x0);
    void close();
    void flush();
    void write(int x0);
    void write(java.lang.String x0);
}
")
("java.lang" "
public interface Appendable {
    java.lang.Appendable append(char x0);
    java.lang.Appendable append(java.lang.CharSequence x0);
    java.lang.Appendable append(java.lang.CharSequence x0, int x1, int x2);
}
public class ArrayIndexOutOfBoundsException extends IndexOutOfBoundsException {
    ArrayIndexOutOfBoundsException();
    ArrayIndexOutOfBoundsException(java.lang.String x0);
}
public class AssertionError extends Error {
    AssertionError();
    AssertionError(java.lang.Object x0);
}
public interface AutoCloseable {
    void close();
}
public final class Boolean implements java.io.Serializable, Comparable<Boolean> {
    static java.lang.Boolean FALSE;
    static java.lang.Boolean TRUE;
    boolean booleanValue();
    static boolean getBoolean(java.lang.String x0);
    static boolean parseBoolean(java.lang.String x0);
    static java.lang.Boolean valueOf(java.lang.String x0);
    static java.lang.Boolean valueOf(boolean x0);
    public static final Class<Boolean> TYPE;
    static String toString(boolean b);
    public int compareTo(Boolean o);
}
public final class Byte extends Number implements Comparable<Byte> {
    byte byteValue();
    static java.lang.Byte valueOf(byte x0);
    public static final byte MAX_VALUE = 127;
    public static final byte MIN_VALUE = -128;
    public int compareTo(Byte o);
    public static final Class<Byte> TYPE;
}
public interface CharSequence {
    char charAt(int i);
    boolean equals(java.lang.Object x0);
    int length();
    java.lang.CharSequence subSequence(int x0, int x1);
    java.lang.String toString();
    default boolean isEmpty();
}
public final class Character implements java.io.Serializable, Comparable<Character> {
    static byte DIRECTIONALITY_LEFT_TO_RIGHT;
    static byte DIRECTIONALITY_RIGHT_TO_LEFT;
    static byte DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC;
    static int charCount(int x0);
    char charValue();
    static int codePointAt(java.lang.CharSequence x0, int x1);
    static int digit(char x0, int x1);
    static byte getDirectionality(char x0);
    static byte getDirectionality(int x0);
    static boolean isDigit(char x0);
    static boolean isDigit(int x0);
    static boolean isHighSurrogate(char x0);
    static boolean isISOControl(char x0);
    static boolean isLetter(char x0);
    static boolean isLetterOrDigit(int x0);
    static boolean isLowSurrogate(char x0);
    static boolean isWhitespace(char x0);
    static int offsetByCodePoints(java.lang.CharSequence x0, int x1, int x2);
    static char[] toChars(int x0);
    static int toCodePoint(char x0, char x1);
    static char toUpperCase(char x0);
    static int toUpperCase(int x0);
    static java.lang.Character valueOf(char x0);
    public static final Class<Character> TYPE;
    public int compareTo(Character o);
}
public final class Class<T> {
    T cast(Object o);
    java.lang.String descriptorString();
    static Class<?> forName(String n);
    static Class<?> forName(String n, boolean i, ClassLoader l);
    ClassLoader getClassLoader();
    Class<?> getComponentType();
    java.lang.reflect.Constructor<T> getConstructor(Class<?>... p);
    java.lang.reflect.Constructor<T> getDeclaredConstructor(Class<?>... p);
    java.lang.reflect.Field getDeclaredField(java.lang.String x0);
    java.lang.reflect.Field getField(java.lang.String x0);
    java.lang.reflect.Method getMethod(String n, Class<?>... p);
    java.lang.reflect.Method[] getMethods();
    java.lang.String getName();
    java.lang.Package getPackage();
    java.lang.String getSimpleName();
    boolean isArray();
    boolean isInstance(java.lang.Object x0);
    java.lang.reflect.Method getDeclaredMethod(String n, Class<?>... p);
    <U> Class<? extends U> asSubclass(Class<U> c);
    T[] getEnumConstants();
    Class<? super T> getSuperclass();
    T newInstance();
}
public class ClassCastException extends RuntimeException {
}
public abstract class ClassLoader {
    ClassLoader(java.lang.String x0, java.lang.ClassLoader x1);
    static boolean registerAsParallelCapable();
    public Class<?> loadClass(String n);
    protected Class<?> loadClass(String n, boolean r);
    protected final Class<?> defineClass(String n, byte[] b, int o, int l);
}
public class ClassNotFoundException extends ReflectiveOperationException {
    ClassNotFoundException(java.lang.String x0);
}
public class CloneNotSupportedException extends Exception {
    CloneNotSupportedException(java.lang.String x0);
}
public interface Cloneable {
}
public interface Comparable<T> {
    int compareTo(T o);
}
public @interface Deprecated {
}
public final class Double extends Number implements Comparable<Double> {
    static double NaN;
    static int compare(double x0, double x1);
    double doubleValue();
    float floatValue();
    static boolean isInfinite(double x0);
    static boolean isNaN(double x0);
    static double longBitsToDouble(long x0);
    long longValue();
    static double parseDouble(java.lang.String x0);
    static java.lang.String toString(double x0);
    static java.lang.Double valueOf(double x0);
    static java.lang.Double valueOf(java.lang.String x0);
    public int compareTo(Double o);
    public static final Class<Double> TYPE;
}
public abstract class Enum<E extends Enum<E>> implements Comparable<E>, java.io.Serializable {
    protected Enum(String n, int o);
    static <T extends Enum<T>> T valueOf(Class<T> c, String n);
    public final String name();
    public final int ordinal();
    public String toString();
    public final boolean equals(Object o);
    public final int compareTo(E o);
    public final int hashCode();
}
public class Error extends Throwable {
}
public class Exception extends Throwable {
    Exception();
    Exception(java.lang.String x0);
    Exception(java.lang.String x0, java.lang.Throwable x1);
    Exception(java.lang.Throwable x0);
    java.lang.String getMessage();
    java.lang.String toString();
}
public class ExceptionInInitializerError extends LinkageError {
    ExceptionInInitializerError(java.lang.Throwable x0);
}
public final class Float extends Number implements Comparable<Float> {
    static float MAX_VALUE;
    static float NEGATIVE_INFINITY;
    static float NaN;
    static int compare(float x0, float x1);
    static float float16ToFloat(short x0);
    static int floatToIntBits(float x0);
    static int floatToRawIntBits(float x0);
    float floatValue();
    static float intBitsToFloat(int x0);
    static float parseFloat(java.lang.String x0);
    static java.lang.Float valueOf(float x0);
    public int compareTo(Float o);
    public static final Class<Float> TYPE;
    static boolean isNaN(float f);
    static boolean isInfinite(float f);
    static String toString(float f);
}
public class IllegalAccessException extends ReflectiveOperationException {
}
public class IllegalArgumentException extends RuntimeException {
    IllegalArgumentException();
    IllegalArgumentException(java.lang.String x0);
    IllegalArgumentException(java.lang.String x0, java.lang.Throwable x1);
    IllegalArgumentException(java.lang.Throwable x0);
}
public class IllegalStateException extends RuntimeException {
    IllegalStateException(java.lang.String x0);
    IllegalStateException(java.lang.String x0, java.lang.Throwable x1);
    IllegalStateException(java.lang.Throwable x0);
}
public class IndexOutOfBoundsException extends RuntimeException {
    IndexOutOfBoundsException();
    IndexOutOfBoundsException(java.lang.String x0);
}
public class InstantiationException extends ReflectiveOperationException {
    InstantiationException(java.lang.String x0);
}
public final class Integer extends Number implements Comparable<Integer> {
    public static final int MAX_VALUE = 0x7fffffff;
    public static final int MIN_VALUE = 0x80000000;
    static int bitCount(int x0);
    byte byteValue();
    static int compare(int x0, int x1);
    static java.lang.Integer decode(java.lang.String x0);
    static java.lang.Integer getInteger(java.lang.String x0, int x1);
    int intValue();
    static int numberOfLeadingZeros(int x0);
    static int parseInt(java.lang.String x0);
    static int parseInt(java.lang.String x0, int x1);
    static int parseUnsignedInt(java.lang.String x0, int x1);
    static int reverseBytes(int x0);
    short shortValue();
    static java.lang.String toHexString(int x0);
    static java.lang.String toString(int x0);
    static java.lang.Integer valueOf(int x0);
    static java.lang.Integer valueOf(java.lang.String x0);
    public int compareTo(Integer o);
    public static final Class<Integer> TYPE;
    static int sum(int a, int b);
    static int max(int a, int b);
    static int min(int a, int b);
}
public class InterruptedException extends Exception {
}
public interface Iterable<T> {
    java.util.Iterator<T> iterator();
    default void forEach(java.util.function.Consumer<? super T> a);
}
public class LinkageError extends Error {
}
public final class Long extends Number implements Comparable<Long> {
    public static final long MAX_VALUE = 0x7fffffffffffffffL;
    public static final long MIN_VALUE = 0x8000000000000000L;
    static int hashCode(long x0);
    long longValue();
    static long parseLong(java.lang.String x0);
    static long parseLong(java.lang.String x0, int x1);
    static long reverseBytes(long x0);
    static java.lang.String toString(long x0);
    static java.lang.Long valueOf(long x0);
    static java.lang.Long valueOf(java.lang.String x0);
    public int compareTo(Long o);
    public static final Class<Long> TYPE;
    static int compare(long a, long b);
}
public final class Math {
    public static final double PI = 3.141592653589793;
    static double abs(double x0);
    static float abs(float x0);
    static int abs(int x0);
    static long abs(long x0);
    static double asin(double x0);
    static double atan2(double x0, double x1);
    static double ceil(double x0);
    static double cos(double x0);
    static double exp(double x0);
    static double floor(double x0);
    static double hypot(double x0, double x1);
    static double max(double x0, double x1);
    static float max(float x0, float x1);
    static int max(int x0, int x1);
    static long max(long x0, long x1);
    static double min(double x0, double x1);
    static float min(float x0, float x1);
    static int min(int x0, int x1);
    static long min(long x0, long x1);
    static double pow(double x0, double x1);
    static double rint(double x0);
    static long round(double x0);
    static int round(float x0);
    static float scalb(float x0, int x1);
    static float signum(float x0);
    static double sin(double x0);
    static double sqrt(double x0);
    static double tan(double x0);
    static double toDegrees(double x0);
    static double toRadians(double x0);
    public static final double E = 2.718281828459045;
}
public class NoSuchFieldException extends ReflectiveOperationException {
}
public class NoSuchMethodException extends ReflectiveOperationException {
}
public class NullPointerException extends RuntimeException {
    NullPointerException();
    NullPointerException(java.lang.String x0);
}
public abstract class Number implements java.io.Serializable {
    Number();
    double doubleValue();
    boolean equals(java.lang.Object x0);
    float floatValue();
    int intValue();
    long longValue();
    short shortValue();
}
public class NumberFormatException extends IllegalArgumentException {
    NumberFormatException(java.lang.String x0);
}
public class Object {
    Object();
    java.lang.Object clone();
    boolean equals(java.lang.Object x0);
    void finalize();
    final native java.lang.Class<?> getClass();
    void notifyAll();
    java.lang.String toString();
    void wait();
    public int hashCode();
    public final void notify();
    public final void wait(long a);
    public final void wait(long a, int b);
}
public @interface Override {
}
public class Package {
    java.lang.String getName();
}
public interface ProcessHandle {
    static java.lang.ProcessHandle current();
    long pid();
}
public interface Readable {
}
public abstract class Record {
    Record();
}
public class ReflectiveOperationException extends Exception {
}
public interface Runnable {
    void run();
}
public class Runtime {
    int availableProcessors();
    long freeMemory();
    static java.lang.Runtime getRuntime();
    void halt(int x0);
    long maxMemory();
    long totalMemory();
}
public class RuntimeException extends Exception {
    RuntimeException();
    RuntimeException(java.lang.String x0);
    RuntimeException(java.lang.String x0, java.lang.Throwable x1);
    RuntimeException(java.lang.Throwable x0);
    java.lang.String getMessage();
}
public class SecurityException extends RuntimeException {
    SecurityException(java.lang.String x0);
}
public final class Short extends Number implements Comparable<Short> {
    static short parseShort(java.lang.String x0);
    static short reverseBytes(short x0);
    short shortValue();
    static java.lang.Short valueOf(short x0);
    public static final short MAX_VALUE = 32767;
    public static final short MIN_VALUE = -32768;
    public int compareTo(Short o);
    public static final Class<Short> TYPE;
}
public class StackTraceElement {
    java.lang.String getClassName();
    java.lang.String getFileName();
    int getLineNumber();
    java.lang.String getMethodName();
}
public final class StackWalker {
    static java.lang.StackWalker getInstance(java.lang.StackWalker.Option x0);
    <T> T walk(java.util.function.Function<? super java.util.stream.Stream<StackWalker.StackFrame>, ? extends T> f);
    public enum Option {
        RETAIN_CLASS_REFERENCE;
    }
    public static interface StackFrame {
        Class<?> getDeclaringClass();
    }
}
public final class String implements java.io.Serializable, Comparable<String>, CharSequence, java.lang.constant.Constable {
    String(byte[] x0, int x1, int x2, java.nio.charset.Charset x3);
    String(byte[] x0, java.lang.String x1);
    String(byte[] x0, java.nio.charset.Charset x1);
    String(char[] x0);
    String(char[] x0, int x1, int x2);
    char charAt(int x0);
    java.util.stream.IntStream chars();
    int codePointAt(int x0);
    int compareTo(java.lang.String x0);
    boolean contains(java.lang.CharSequence x0);
    boolean endsWith(java.lang.String x0);
    boolean equals(java.lang.Object x0);
    boolean equalsIgnoreCase(java.lang.String x0);
    static String format(String f, Object... a);
    static String format(java.util.Locale l, String f, Object... a);
    byte[] getBytes(java.lang.String x0);
    byte[] getBytes(java.nio.charset.Charset x0);
    void getChars(int x0, int x1, char[] x2, int x3);
    int hashCode();
    int indexOf(int x0);
    int indexOf(int x0, int x1);
    int indexOf(java.lang.String x0);
    int indexOf(java.lang.String x0, int x1);
    boolean isBlank();
    boolean isEmpty();
    int lastIndexOf(int x0);
    int length();
    boolean matches(java.lang.String x0);
    boolean regionMatches(boolean x0, int x1, java.lang.String x2, int x3, int x4);
    java.lang.String repeat(int x0);
    java.lang.String replace(char x0, char x1);
    java.lang.String replace(java.lang.CharSequence x0, java.lang.CharSequence x1);
    java.lang.String replaceAll(java.lang.String x0, java.lang.String x1);
    java.lang.String[] split(java.lang.String x0);
    java.lang.String[] split(java.lang.String x0, int x1);
    boolean startsWith(java.lang.String x0);
    boolean startsWith(java.lang.String x0, int x1);
    java.lang.String substring(int x0);
    java.lang.String substring(int x0, int x1);
    char[] toCharArray();
    java.lang.String toLowerCase();
    java.lang.String toLowerCase(java.util.Locale x0);
    java.lang.String toUpperCase();
    java.lang.String toUpperCase(java.util.Locale x0);
    java.lang.String trim();
    static java.lang.String valueOf(char x0);
    static java.lang.String valueOf(float x0);
    static java.lang.String valueOf(int x0);
    static java.lang.String valueOf(long x0);
    static java.lang.String valueOf(java.lang.Object x0);
    static String valueOf(Object o);
    static String valueOf(int i);
    static String valueOf(long i);
    static String valueOf(char i);
    static String valueOf(boolean i);
    static String valueOf(float i);
    static String valueOf(double i);
    static String valueOf(char[] i);
    static String valueOf(char[] i, int a, int b);
    static String join(CharSequence d, CharSequence... e);
    static String join(CharSequence d, Iterable<? extends CharSequence> e);
    boolean isEmpty();
    String intern();
    String trim();
    int length();
}
public final class StringBuffer implements java.io.Serializable, Comparable<StringBuffer>, CharSequence {
    java.lang.StringBuffer append(java.lang.String x0);
    java.lang.StringBuffer insert(int x0, java.lang.String x1);
}
public final class StringBuilder implements java.io.Serializable, Comparable<StringBuilder>, CharSequence {
    StringBuilder();
    StringBuilder(int x0);
    StringBuilder(java.lang.String x0);
    java.lang.StringBuilder append(char x0);
    java.lang.StringBuilder append(double x0);
    java.lang.StringBuilder append(float x0);
    java.lang.StringBuilder append(int x0);
    java.lang.StringBuilder append(long x0);
    java.lang.StringBuilder append(java.lang.CharSequence x0);
    java.lang.StringBuilder append(java.lang.CharSequence x0, int x1, int x2);
    java.lang.StringBuilder append(java.lang.Object x0);
    java.lang.StringBuilder append(java.lang.String x0);
    java.lang.StringBuilder append(boolean x0);
    char charAt(int x0);
    void getChars(int x0, int x1, char[] x2, int x3);
    java.lang.StringBuilder insert(int x0, java.lang.String x1);
    int length();
    java.lang.StringBuilder replace(int x0, int x1, java.lang.String x2);
    void setLength(int x0);
    java.lang.String toString();
}
public class StringIndexOutOfBoundsException extends IndexOutOfBoundsException {
}
public class System {
    static java.io.PrintStream err;
    static void arraycopy(java.lang.Object x0, int x1, java.lang.Object x2, int x3, int x4);
    static long currentTimeMillis();
    static void exit(int x0);
    static java.lang.String getProperty(java.lang.String x0);
    static java.lang.String getProperty(java.lang.String x0, java.lang.String x1);
    static java.lang.String getenv(java.lang.String x0);
    static int identityHashCode(java.lang.Object x0);
    static java.lang.String mapLibraryName(java.lang.String x0);
    static long nanoTime();
    static java.lang.String setProperty(java.lang.String x0, java.lang.String x1);
}
public class Thread implements Runnable {
    Thread(java.lang.Runnable x0, java.lang.String x1);
    Thread(java.lang.String x0);
    static java.lang.Thread currentThread();
    static java.lang.Thread.UncaughtExceptionHandler getDefaultUncaughtExceptionHandler();
    java.lang.String getName();
    void interrupt();
    void setDaemon(boolean x0);
    static void setDefaultUncaughtExceptionHandler(java.lang.Thread.UncaughtExceptionHandler x0);
    static void sleep(long x0);
    void start();
    long threadId();
    public final boolean isAlive();
    public final void join();
    public final synchronized void join(long m);
    public boolean isInterrupted();
    public static boolean interrupted();
    public final void setPriority(int p);
    public final boolean isDaemon();
    public static interface UncaughtExceptionHandler {
        void uncaughtException(Thread t, Throwable e);
    }
}
public class ThreadLocal<T> {
    ThreadLocal();
    T get();
    void set(T v);
    static <S> ThreadLocal<S> withInitial(java.util.function.Supplier<? extends S> s);
}
public class Throwable implements java.io.Serializable {
    java.lang.Throwable getCause();
    java.lang.Class<?> getClass();
    java.lang.String getMessage();
    java.lang.StackTraceElement[] getStackTrace();
    void printStackTrace(java.io.PrintWriter x0);
    public synchronized Throwable initCause(Throwable c);
    public Throwable getCause();
    public String getMessage();
    public StackTraceElement[] getStackTrace();
    public void setStackTrace(StackTraceElement[] t);
    public String getLocalizedMessage();
    public void printStackTrace();
    public synchronized Throwable fillInStackTrace();
    public final synchronized void addSuppressed(Throwable t);
}
public class UnsatisfiedLinkError extends LinkageError {
    UnsatisfiedLinkError(java.lang.String x0);
}
public class UnsupportedOperationException extends RuntimeException {
    UnsupportedOperationException();
    UnsupportedOperationException(java.lang.String x0);
}
public final class Void {
    public static final Class<Void> TYPE;
}
")
("java.lang.annotation" "
public interface Annotation {
    boolean equals(Object o);
    int hashCode();
    String toString();
    Class<? extends Annotation> annotationType();
}
public enum ElementType {
    ;
}
public @interface Retention {
}
public enum RetentionPolicy {
    ;
}
public @interface Target {
}
")
("java.lang.constant" "
public interface Constable {
}
")
("java.lang.invoke" "
public abstract class MethodHandle {
    native java.lang.Object invokeExact(java.lang.Object... x0);
}
public class MethodHandles {
    static java.lang.invoke.MethodHandles.Lookup lookup();
    public static final class Lookup {
        java.lang.invoke.MethodHandle findStatic(java.lang.Class<?> x0, java.lang.String x1, java.lang.invoke.MethodType x2);
    }
}
public class MethodType {
    static java.lang.invoke.MethodType methodType(java.lang.Class<?> x0, java.lang.Class<?> x1);
}
")
("java.lang.management" "
public class ManagementFactory {
    static java.lang.management.ThreadMXBean getThreadMXBean();
}
public interface ThreadMXBean {
    long getCurrentThreadCpuTime();
}
")
("java.lang.ref" "
public final class Cleaner {
    static java.lang.ref.Cleaner create();
    java.lang.ref.Cleaner.Cleanable register(java.lang.Object x0, java.lang.Runnable x1);
    public static interface Cleanable {
        void clean();
    }
}
public abstract class Reference<T> {
    public T get();
    public void clear();
}
public class WeakReference<T> extends Reference<T> {
    public WeakReference(T r);
}
")
("java.lang.reflect" "
public class AccessibleObject {
    public void setAccessible(boolean f);
}
public class Array {
    static java.lang.Object get(java.lang.Object x0, int x1);
    static int getLength(java.lang.Object x0);
    static java.lang.Object newInstance(java.lang.Class<?> x0, int x1);
}
public final class Constructor<T> extends Executable {
    public T newInstance(Object... a);
}
public abstract class Executable extends AccessibleObject {
    java.lang.Class<?>[] getParameterTypes();
}
public final class Field extends AccessibleObject {
    java.lang.Object get(java.lang.Object x0);
    int getInt(java.lang.Object x0);
    int getModifiers();
    java.lang.Class<?> getType();
    void setAccessible(boolean x0);
}
public interface InvocationHandler {
    Object invoke(Object p, Method m, Object[] a);
}
public class InvocationTargetException extends ReflectiveOperationException {
    java.lang.Throwable getCause();
}
public final class Method extends Executable {
    java.lang.String getName();
    int getParameterCount();
    java.lang.Class<?>[] getParameterTypes();
    java.lang.Class<?> getReturnType();
    java.lang.Object invoke(java.lang.Object x0, java.lang.Object... x1);
}
public class Modifier {
    static boolean isStatic(int x0);
}
public interface Type {
}
")
("java.math" "
public class BigDecimal extends Number implements Comparable<BigDecimal> {
    public int compareTo(BigDecimal o);
}
public class BigInteger extends Number implements Comparable<BigInteger> {
    static java.math.BigInteger ONE;
    public int compareTo(BigInteger o);
}
public enum RoundingMode {
    ;
    static java.math.RoundingMode valueOf(int x0);
}
")
("java.net" "
public abstract class CacheRequest {
}
public abstract class CacheResponse {
}
public class DatagramSocket implements java.io.Closeable {
}
public abstract class HttpURLConnection extends URLConnection {
    void addRequestProperty(java.lang.String x0, java.lang.String x1);
    java.lang.String getContentEncoding();
    long getContentLengthLong();
    java.lang.String getContentType();
    java.io.InputStream getErrorStream();
    java.util.Map<java.lang.String, java.util.List<java.lang.String>> getHeaderFields();
    java.io.InputStream getInputStream();
    java.io.OutputStream getOutputStream();
    int getResponseCode();
    java.lang.String getResponseMessage();
    void setChunkedStreamingMode(int x0);
    void setConnectTimeout(int x0);
    void setDoOutput(boolean x0);
    void setFixedLengthStreamingMode(long x0);
    void setInstanceFollowRedirects(boolean x0);
    void setReadTimeout(int x0);
    void setRequestMethod(java.lang.String x0);
    void setRequestProperty(java.lang.String x0, java.lang.String x1);
    void setUseCaches(boolean x0);
}
public final class Inet4Address extends InetAddress {
}
public final class Inet6Address extends InetAddress {
}
public class InetAddress implements java.io.Serializable {
    static java.net.InetAddress[] getAllByName(java.lang.String x0);
    static java.net.InetAddress getByAddress(java.lang.String x0, byte[] x1);
    static java.net.InetAddress getByName(java.lang.String x0);
    java.lang.String getHostAddress();
    static java.net.InetAddress getLoopbackAddress();
}
public class InetSocketAddress extends SocketAddress {
    InetSocketAddress(java.lang.String x0, int x1);
    InetSocketAddress(java.net.InetAddress x0, int x1);
}
public class MalformedURLException extends java.io.IOException {
}
public class Proxy {
    static java.net.Proxy NO_PROXY;
    Proxy(java.net.Proxy.Type x0, java.net.SocketAddress x1);
    public enum Type {
        SOCKS;
    }
}
public abstract class ProxySelector {
    ProxySelector();
    static void setDefault(java.net.ProxySelector x0);
}
public abstract class ResponseCache {
    ResponseCache();
    static java.net.ResponseCache getDefault();
    static void setDefault(java.net.ResponseCache x0);
}
public class Socket implements java.io.Closeable {
    Socket();
    void bind(java.net.SocketAddress x0);
    void connect(java.net.SocketAddress x0, int x1);
    boolean isClosed();
}
public abstract class SocketAddress implements java.io.Serializable {
}
public final class URI implements Comparable<URI>, java.io.Serializable {
    URI(java.lang.String x0);
    static java.net.URI create(java.lang.String x0);
    java.lang.String getHost();
    java.lang.String getPath();
    int getPort();
    java.lang.String getRawQuery();
    java.lang.String getScheme();
    boolean isAbsolute();
    java.net.URI resolve(java.net.URI x0);
    java.lang.String toASCIIString();
    java.net.URL toURL();
    public int compareTo(URI u);
}
public class URISyntaxException extends Exception {
}
public final class URL implements java.io.Serializable {
    java.net.URLConnection openConnection();
}
public abstract class URLConnection {
}
public class URLDecoder {
    static java.lang.String decode(java.lang.String x0, java.lang.String x1);
}
public class URLEncoder {
    static java.lang.String encode(java.lang.String x0, java.lang.String x1);
}
public class UnknownHostException extends java.io.IOException {
    UnknownHostException(java.lang.String x0);
}
")
("java.net.spi" "
public interface InetAddressResolver {
    java.lang.String lookupByAddress(byte[] x0);
    java.util.stream.Stream<java.net.InetAddress> lookupByName(java.lang.String x0, java.net.spi.InetAddressResolver.LookupPolicy x1);
    public static class LookupPolicy {
        static int IPV4;
        static int IPV6;
        int characteristics();
    }
}
public abstract class InetAddressResolverProvider {
    InetAddressResolverProvider();
    public static interface Configuration {
        java.net.spi.InetAddressResolver builtinResolver();
    }
}
")
("java.nio" "
public abstract class Buffer {
    java.lang.Object array();
    int arrayOffset();
    boolean hasArray();
    boolean isDirect();
    int position();
    public int position();
    public Buffer position(int p);
    public final int limit();
    public Buffer limit(int l);
    public Buffer flip();
    public final int remaining();
    public final boolean hasRemaining();
    public Buffer rewind();
    public Buffer clear();
    public final int capacity();
    public Buffer mark();
    public Buffer reset();
}
public abstract class ByteBuffer extends Buffer implements Comparable<ByteBuffer> {
    static java.nio.ByteBuffer allocate(int x0);
    static java.nio.ByteBuffer allocateDirect(int x0);
    byte[] array();
    int capacity();
    java.nio.ByteBuffer duplicate();
    byte get();
    byte get(int x0);
    java.nio.ByteBuffer get(int x0, byte[] x1);
    java.nio.ByteBuffer get(byte[] x0);
    char getChar();
    double getDouble();
    float getFloat();
    int getInt();
    int getInt(int x0);
    long getLong();
    short getShort();
    short getShort(int x0);
    boolean hasRemaining();
    int limit();
    java.nio.ByteBuffer order(java.nio.ByteOrder x0);
    int position();
    java.nio.ByteBuffer position(int x0);
    java.nio.ByteBuffer put(byte x0);
    java.nio.ByteBuffer put(int x0, byte[] x1);
    java.nio.ByteBuffer put(byte[] x0, int x1, int x2);
    java.nio.ByteBuffer putChar(char x0);
    java.nio.ByteBuffer putDouble(double x0);
    java.nio.ByteBuffer putFloat(float x0);
    java.nio.ByteBuffer putInt(int x0);
    java.nio.ByteBuffer putInt(int x0, int x1);
    java.nio.ByteBuffer putLong(long x0);
    java.nio.ByteBuffer putShort(int x0, short x1);
    java.nio.ByteBuffer putShort(short x0);
    int remaining();
    java.nio.ByteBuffer slice();
    static java.nio.ByteBuffer wrap(byte[] x0);
    static java.nio.ByteBuffer wrap(byte[] x0, int x1, int x2);
    public int compareTo(ByteBuffer b);
    public abstract byte get();
    public abstract byte get(int i);
}
public class ByteOrder {
    static java.nio.ByteOrder BIG_ENDIAN;
    static java.nio.ByteOrder LITTLE_ENDIAN;
    static java.nio.ByteOrder nativeOrder();
}
public abstract class CharBuffer extends Buffer implements CharSequence {
}
public abstract class DoubleBuffer extends Buffer {
}
public abstract class FloatBuffer extends Buffer {
}
public abstract class IntBuffer extends Buffer {
    java.nio.IntBuffer get(int[] x0, int x1, int x2);
    java.nio.IntBuffer put(int x0);
    int remaining();
}
public abstract class LongBuffer extends Buffer {
}
public abstract class ShortBuffer extends Buffer {
}
")
("java.nio.channels" "
public abstract class FileChannel implements java.io.Closeable {
    long position();
    java.nio.channels.FileChannel position(long x0);
    int read(java.nio.ByteBuffer x0, long x1);
    long size();
}
")
("java.nio.charset" "
public abstract class Charset implements Comparable<Charset> {
    static java.nio.charset.Charset forName(java.lang.String x0);
    public int compareTo(Charset c);
}
public class StandardCharsets {
    static java.nio.charset.Charset ISO_8859_1;
    static java.nio.charset.Charset US_ASCII;
    static java.nio.charset.Charset UTF_16BE;
    static java.nio.charset.Charset UTF_8;
}
")
("java.nio.file" "
public class ClosedWatchServiceException extends IllegalStateException {
}
public interface CopyOption {
}
public class FileSystem {
    java.nio.file.WatchService newWatchService();
}
public class FileSystems {
    static java.nio.file.FileSystem getDefault();
}
public class Files {
    static java.nio.file.Path copy(java.nio.file.Path x0, java.nio.file.Path x1, java.nio.file.CopyOption... x2);
    static java.nio.file.Path createSymbolicLink(java.nio.file.Path x0, java.nio.file.Path x1, java.nio.file.attribute.FileAttribute<?>... x2);
    static boolean exists(java.nio.file.Path x0, java.nio.file.LinkOption... x1);
    static java.nio.file.attribute.FileTime getLastModifiedTime(java.nio.file.Path x0, java.nio.file.LinkOption... x1);
    static boolean isDirectory(java.nio.file.Path x0, java.nio.file.LinkOption... x1);
    static boolean isSymbolicLink(java.nio.file.Path x0);
    static byte[] readAllBytes(java.nio.file.Path x0);
    static java.util.List<java.lang.String> readAllLines(java.nio.file.Path x0);
    static java.nio.file.Path readSymbolicLink(java.nio.file.Path x0);
    static long size(java.nio.file.Path x0);
    static java.nio.file.Path write(java.nio.file.Path x0, byte[] x1, java.nio.file.OpenOption... x2);
}
public enum LinkOption implements java.nio.file.CopyOption {
    ;
    static java.nio.file.LinkOption NOFOLLOW_LINKS;
}
public interface OpenOption {
}
public interface Path extends Comparable<Path>, Iterable<Path> {
    boolean equals(java.lang.Object x0);
    static java.nio.file.Path of(java.lang.String x0, java.lang.String... x1);
    java.lang.String toString();
    default WatchKey register(WatchService w, WatchEvent.Kind<?>... k);
}
public class Paths {
    static java.nio.file.Path get(java.lang.String x0, java.lang.String... x1);
}
public class StandardWatchEventKinds {
    static java.nio.file.WatchEvent.Kind<java.nio.file.Path> ENTRY_CREATE;
    static java.nio.file.WatchEvent.Kind<java.nio.file.Path> ENTRY_DELETE;
    static java.nio.file.WatchEvent.Kind<java.nio.file.Path> ENTRY_MODIFY;
}
public interface WatchEvent<T> {
    T context();
    java.nio.file.WatchEvent.Kind<T> kind();
    public static interface Kind<T> {
    }
}
public interface WatchKey {
    java.util.List<java.nio.file.WatchEvent<?>> pollEvents();
    boolean reset();
}
public interface WatchService extends java.io.Closeable {
    void close();
    java.nio.file.WatchKey take();
}
")
("java.nio.file.attribute" "
public interface FileAttribute<T> {
}
public class FileTime {
    long toMillis();
}
")
("java.security" "
public class GeneralSecurityException extends Exception {
}
public class InvalidParameterException extends IllegalArgumentException {
    InvalidParameterException(java.lang.String x0);
}
public class KeyException extends GeneralSecurityException {
}
public class KeyManagementException extends KeyException {
}
public class KeyStore {
}
public class KeyStoreException extends GeneralSecurityException {
}
public abstract class MessageDigest {
    byte[] digest(byte[] x0);
    static java.security.MessageDigest getInstance(java.lang.String x0);
}
public class NoSuchAlgorithmException extends GeneralSecurityException {
}
public interface Principal {
    String getName();
}
public class SecureRandom extends java.util.Random {
}
public abstract class Signature {
}
public class UnrecoverableEntryException extends GeneralSecurityException {
}
public class UnrecoverableKeyException extends UnrecoverableEntryException {
}
")
("java.security.cert" "
public abstract class Certificate {
}
public class CertificateException extends java.security.GeneralSecurityException {
}
public class CertificateParsingException extends CertificateException {
}
public abstract class X509Certificate extends Certificate {
    javax.security.auth.x500.X500Principal getIssuerX500Principal();
    java.util.Date getNotAfter();
    java.util.Date getNotBefore();
    java.util.Collection<java.util.List<?>> getSubjectAlternativeNames();
    javax.security.auth.x500.X500Principal getSubjectX500Principal();
}
")
("java.security.spec" "
public interface AlgorithmParameterSpec {
}
")
("java.text" "
public abstract class BreakIterator implements Cloneable {
    static int DONE;
    int current();
    int first();
    int following(int x0);
    static java.text.BreakIterator getCharacterInstance();
    static java.text.BreakIterator getLineInstance(java.util.Locale x0);
    int next();
    int preceding(int x0);
    void setText(java.lang.String x0);
    public static final int DONE = -1;
}
public abstract class DateFormat extends Format {
    static int MEDIUM;
    static int SHORT;
    java.lang.String format(java.util.Date x0);
    static java.text.DateFormat getDateInstance(int x0);
    static java.text.DateFormat getTimeInstance(int x0);
}
public class DecimalFormat extends NumberFormat {
    DecimalFormat();
    DecimalFormat(java.lang.String x0);
    DecimalFormat(java.lang.String x0, java.text.DecimalFormatSymbols x1);
    void applyPattern(java.lang.String x0);
    int getGroupingSize();
    void setDecimalFormatSymbols(java.text.DecimalFormatSymbols x0);
    void setGroupingSize(int x0);
    void setRoundingMode(java.math.RoundingMode x0);
    java.lang.String toPattern();
}
public class DecimalFormatSymbols implements Cloneable, java.io.Serializable {
    DecimalFormatSymbols();
    DecimalFormatSymbols(java.util.Locale x0);
    char getDecimalSeparator();
    java.lang.String getExponentSeparator();
    char getGroupingSeparator();
    char getMinusSign();
    char getZeroDigit();
    void setDecimalSeparator(char x0);
    void setGroupingSeparator(char x0);
    void setZeroDigit(char x0);
}
public abstract class Format implements java.io.Serializable, Cloneable {
}
public abstract class NumberFormat extends Format {
    java.lang.String format(double x0);
    java.lang.String format(long x0);
    java.lang.String format(java.lang.Object x0);
    static java.text.NumberFormat getInstance(java.util.Locale x0);
    java.lang.Number parse(java.lang.String x0);
    void setGroupingUsed(boolean x0);
    void setMaximumFractionDigits(int x0);
    void setMinimumFractionDigits(int x0);
}
public class ParseException extends Exception {
}
public class SimpleDateFormat extends DateFormat {
    SimpleDateFormat(java.lang.String x0);
    SimpleDateFormat(java.lang.String x0, java.util.Locale x1);
    java.lang.String format(java.util.Date x0);
    java.util.Date parse(java.lang.String x0);
    void setTimeZone(java.util.TimeZone x0);
}
")
("java.time" "
public class Clock {
    static java.time.Clock systemUTC();
}
public class Duration {
    static java.time.Duration ZERO;
}
public class Instant {
    static java.time.Instant MAX;
    static java.time.Instant MIN;
    java.time.ZonedDateTime atZone(java.time.ZoneId x0);
    static java.time.Instant ofEpochMilli(long x0);
}
public class LocalDate {
    boolean equals(java.lang.Object x0);
    static java.time.LocalDate now(java.time.ZoneId x0);
}
public class ZoneId {
    static java.time.ZoneId systemDefault();
}
public class ZonedDateTime {
    java.time.LocalDate toLocalDate();
}
")
("java.util" "
public abstract class AbstractCollection<E> implements Collection<E> {
}
public abstract class AbstractList<E> extends AbstractCollection<E> implements List<E> {
    protected AbstractList();
    public abstract E get(int i);
}
public abstract class AbstractMap<K, V> implements Map<K, V> {
}
public abstract class AbstractSet<E> extends AbstractCollection<E> implements Set<E> {
}
public class ArrayDeque<E> extends AbstractCollection<E> implements Deque<E>, Cloneable, java.io.Serializable {
    public ArrayDeque();
    public ArrayDeque(int n);
    public ArrayDeque(Collection<? extends E> c);
    public boolean add(E e);
    public E poll();
    public void addLast(E e);
    public void addFirst(E e);
    public E peek();
    public E peekFirst();
    public E peekLast();
    public E pollFirst();
    public E pollLast();
    public E pop();
    public void push(E e);
    public boolean offer(E e);
    public boolean offerLast(E e);
    public E remove();
    public boolean remove(Object o);
    public E removeFirst();
    public E removeLast();
    public E getFirst();
    public E getLast();
    public java.util.Iterator<E> iterator();
}
public class ArrayList<E> extends AbstractList<E> implements List<E>, RandomAccess, Cloneable, java.io.Serializable {
    public ArrayList();
    public ArrayList(int n);
    public ArrayList(Collection<? extends E> c);
    public boolean add(E e);
    public void add(int i, E e);
    public boolean addAll(Collection<? extends E> c);
    public E get(int i);
    public E remove(int i);
    public boolean remove(Object o);
    public E set(int i, E e);
}
public class Arrays {
    static <T> List<T> asList(T... a);
    static int binarySearch(int[] x0, int x1);
    static int binarySearch(int[] x0, int x1, int x2, int x3);
    static int binarySearch(long[] x0, int x1, int x2, long x3);
    static int[] copyOf(int[] a, int n);
    static long[] copyOf(long[] a, int n);
    static byte[] copyOf(byte[] a, int n);
    static char[] copyOf(char[] a, int n);
    static float[] copyOf(float[] a, int n);
    static boolean[] copyOf(boolean[] a, int n);
    static <T> T[] copyOf(T[] a, int n);
    static double[] copyOf(double[] a, int n);
    static short[] copyOf(short[] a, int n);
    static int[] copyOfRange(int[] a, int n, int m);
    static byte[] copyOfRange(byte[] a, int n, int m);
    static char[] copyOfRange(char[] a, int n, int m);
    static <T> T[] copyOfRange(T[] a, int n, int m);
    static long[] copyOfRange(long[] a, int n, int m);
    static float[] copyOfRange(float[] a, int n, int m);
    static boolean equals(byte[] x0, byte[] x1);
    static boolean equals(float[] x0, float[] x1);
    static boolean equals(int[] x0, int[] x1);
    static boolean equals(java.lang.Object[] x0, java.lang.Object[] x1);
    static void fill(char[] x0, char x1);
    static void fill(char[] x0, int x1, int x2, char x3);
    static void fill(float[] x0, float x1);
    static void fill(int[] x0, int x1);
    static void fill(java.lang.Object[] x0, int x1, int x2, java.lang.Object x3);
    static void fill(java.lang.Object[] x0, java.lang.Object x1);
    static int hashCode(byte[] x0);
    static int hashCode(float[] x0);
    static int hashCode(int[] x0);
    static int hashCode(java.lang.Object[] x0);
    static void sort(int[] a);
    static void sort(long[] a);
    static void sort(Object[] a);
    static <T> void sort(T[] a, Comparator<? super T> c);
    static <T> java.util.stream.Stream<T> stream(T[] a);
    static java.util.stream.IntStream stream(int[] a);
    static java.lang.String toString(float[] x0);
    static java.lang.String toString(int[] x0);
    static java.lang.String toString(java.lang.Object[] x0);
}
public class Base64 {
    static java.util.Base64.Decoder getDecoder();
    static java.util.Base64.Encoder getEncoder();
    static java.util.Base64.Encoder getUrlEncoder();
    public static class Decoder {
        byte[] decode(java.lang.String x0);
    }
    public static class Encoder {
        java.lang.String encodeToString(byte[] x0);
        java.util.Base64.Encoder withoutPadding();
    }
}
public class BitSet implements Cloneable, java.io.Serializable {
    BitSet();
    java.lang.Object clone();
    boolean get(int x0);
    int nextSetBit(int x0);
    void set(int x0);
}
public abstract class Calendar implements java.io.Serializable, Cloneable, Comparable<Calendar> {
    static int DAY_OF_MONTH;
    static int HOUR_OF_DAY;
    static int MINUTE;
    static int MONTH;
    static int SATURDAY;
    static int SUNDAY;
    static int YEAR;
    void clear();
    int get(int x0);
    int getFirstDayOfWeek();
    static java.util.Calendar getInstance();
    java.util.Date getTime();
    long getTimeInMillis();
    void set(int x0, int x1, int x2);
    void setTimeInMillis(long x0);
    public static final int ERA = 0;
    public static final int YEAR = 1;
    public static final int MONTH = 2;
    public static final int DAY_OF_MONTH = 5;
    public static final int HOUR = 10;
    public static final int HOUR_OF_DAY = 11;
    public static final int MINUTE = 12;
    public static final int SECOND = 13;
    public static final int MILLISECOND = 14;
    public int compareTo(Calendar c);
}
public interface Collection<E> extends Iterable<E> {
    boolean add(E e);
    Iterator<E> iterator();
    default boolean removeIf(java.util.function.Predicate<? super E> p);
    boolean addAll(Collection<? extends E> c);
    Object[] toArray();
    <T> T[] toArray(T[] a);
    default java.util.stream.Stream<E> stream();
    int size();
    boolean isEmpty();
    boolean contains(Object o);
    boolean remove(Object o);
    void clear();
    boolean containsAll(Collection<?> c);
    boolean removeAll(Collection<?> c);
    boolean retainAll(Collection<?> c);
}
public class Collections {
    static <T> boolean addAll(Collection<? super T> c, T... a);
    static <T> Enumeration<T> emptyEnumeration();
    static final <T> List<T> emptyList();
    static final <K, V> Map<K, V> emptyMap();
    static final <T> Set<T> emptySet();
    static <T> Enumeration<T> enumeration(Collection<T> c);
    static <E> Set<E> newSetFromMap(Map<E, Boolean> m);
    static <T> List<T> singletonList(T o);
    static <T extends Comparable<? super T>> void sort(List<T> l);
    static <T> void sort(List<T> l, Comparator<? super T> c);
    static <T> List<T> unmodifiableList(List<? extends T> l);
    static <K, V> Map<K, V> unmodifiableMap(Map<? extends K, ? extends V> l);
    static <T> Set<T> unmodifiableSet(Set<? extends T> l);
    static <T> Collection<T> unmodifiableCollection(Collection<? extends T> l);
    static <T> Set<T> singleton(T o);
    static <K, V> Map<K, V> singletonMap(K k, V v);
    static <T> ArrayList<T> list(Enumeration<T> e);
    static <T> Iterator<T> emptyIterator();
    static <T> List<T> synchronizedList(List<T> l);
    static <K, V> Map<K, V> synchronizedMap(Map<K, V> l);
    static <T> Set<T> synchronizedSet(Set<T> l);
    static <T> Comparator<T> reverseOrder();
    static <T extends Object & Comparable<? super T>> T max(Collection<? extends T> c);
    static <T extends Object & Comparable<? super T>> T min(Collection<? extends T> c);
}
public interface Comparator<T> {
    int compare(T a, T b);
    boolean equals(Object o);
    default Comparator<T> reversed();
    static <T extends Comparable<? super T>> Comparator<T> naturalOrder();
}
public class ConcurrentModificationException extends RuntimeException {
}
public class Date implements java.io.Serializable, Cloneable, Comparable<Date> {
    Date();
    Date(long x0);
    long getTime();
    public int compareTo(Date d);
}
public interface Deque<E> extends Queue<E> {
    void addFirst(E e);
    void addLast(E e);
    E peekFirst();
    E peekLast();
    E pollFirst();
    E pollLast();
    E removeFirst();
    E removeLast();
    void push(E e);
    E pop();
    boolean offerFirst(E e);
    boolean offerLast(E e);
    E getFirst();
    E getLast();
}
public interface Enumeration<E> {
    boolean hasMoreElements();
    E nextElement();
}
public class GregorianCalendar extends Calendar {
    GregorianCalendar(int x0, int x1, int x2);
    long getTimeInMillis();
}
public class HashMap<K, V> extends AbstractMap<K, V> implements Map<K, V>, Cloneable, java.io.Serializable {
    public HashMap();
    public HashMap(int n);
    public HashMap(int n, float f);
    public HashMap(Map<? extends K, ? extends V> m);
    public Set<Map.Entry<K, V>> entrySet();
    public V get(Object k);
    public Set<K> keySet();
    public V put(K k, V v);
    public void putAll(Map<? extends K, ? extends V> m);
    public V remove(Object k);
    public Collection<V> values();
}
public class HashSet<E> extends AbstractSet<E> implements Set<E>, Cloneable, java.io.Serializable {
    public HashSet();
    public HashSet(int n);
    public HashSet(Collection<? extends E> c);
    public boolean add(E e);
}
public class IdentityHashMap<K, V> extends AbstractMap<K, V> implements Map<K, V>, java.io.Serializable, Cloneable {
    public IdentityHashMap();
    public IdentityHashMap(int n);
}
public interface Iterator<E> {
    boolean hasNext();
    E next();
    default void remove();
}
public class LinkedHashMap<K, V> extends HashMap<K, V> implements Map<K, V> {
    public LinkedHashMap();
    public LinkedHashMap(int n);
    public LinkedHashMap(int n, float f);
    public LinkedHashMap(int n, float f, boolean a);
    public LinkedHashMap(Map<? extends K, ? extends V> m);
    protected boolean removeEldestEntry(Map.Entry<K, V> e);
}
public class LinkedHashSet<E> extends HashSet<E> implements Set<E> {
    public LinkedHashSet();
    public LinkedHashSet(int n);
    public LinkedHashSet(Collection<? extends E> c);
}
public interface List<E> extends Collection<E> {
    boolean add(E e);
    void add(int i, E e);
    boolean addAll(Collection<? extends E> c);
    boolean addAll(int i, Collection<? extends E> c);
    static <E> List<E> copyOf(Collection<? extends E> c);
    E get(int i);
    int indexOf(java.lang.Object x0);
    static <E> List<E> of();
    static <E> List<E> of(E e0);
    static <E> List<E> of(E e0, E e1);
    static <E> List<E> of(E e0, E e1, E e2);
    static <E> List<E> of(E e0, E e1, E e2, E e3);
    static <E> List<E> of(E e0, E e1, E e2, E e3, E e4);
    static <E> List<E> of(E e0, E e1, E e2, E e3, E e4, E e5);
    static <E> List<E> of(E e0, E e1, E e2, E e3, E e4, E e5, E e6);
    static <E> List<E> of(E e0, E e1, E e2, E e3, E e4, E e5, E e6, E e7);
    static <E> List<E> of(E e0, E e1, E e2, E e3, E e4, E e5, E e6, E e7, E e8);
    static <E> List<E> of(E e0, E e1, E e2, E e3, E e4, E e5, E e6, E e7, E e8, E e9);
    static <E> List<E> of(E... a);
    boolean remove(Object o);
    E remove(int i);
    E set(int i, E e);
    List<E> subList(int a, int b);
    default void sort(Comparator<? super E> c);
    int indexOf(Object o);
    int lastIndexOf(Object o);
    boolean contains(Object o);
}
public final class Locale implements Cloneable, java.io.Serializable {
    static java.util.Locale CHINESE;
    static java.util.Locale ENGLISH;
    static java.util.Locale JAPANESE;
    static java.util.Locale ROOT;
    static java.util.Locale US;
    boolean equals(java.lang.Object x0);
    static java.util.Locale forLanguageTag(java.lang.String x0);
    java.lang.String getCountry();
    static java.util.Locale getDefault();
    java.lang.String getDisplayName(java.util.Locale x0);
    java.lang.String getLanguage();
    java.lang.String getScript();
    java.lang.String getVariant();
    int hashCode();
    static void setDefault(java.util.Locale x0);
    java.lang.String toLanguageTag();
    java.lang.String toString();
    public static class Builder {
        Builder();
        java.util.Locale build();
        java.util.Locale.Builder setLanguage(java.lang.String x0);
        java.util.Locale.Builder setLocale(java.util.Locale x0);
        java.util.Locale.Builder setRegion(java.lang.String x0);
        java.util.Locale.Builder setScript(java.lang.String x0);
    }
}
public interface Map<K, V> {
    void clear();
    default V computeIfAbsent(K k, java.util.function.Function<? super K, ? extends V> f);
    boolean containsKey(java.lang.Object x0);
    boolean containsValue(java.lang.Object x0);
    static <K, V> Map<K, V> copyOf(Map<? extends K, ? extends V> x0);
    static <K, V> Map.Entry<K, V> entry(K x0, V x1);
    Set<Map.Entry<K, V>> entrySet();
    V get(Object k);
    boolean isEmpty();
    Set<K> keySet();
    static <K, V> Map<K, V> of();
    static <K, V> Map<K, V> of(K k0, V v0);
    static <K, V> Map<K, V> of(K k0, V v0, K k1, V v1);
    static <K, V> Map<K, V> of(K k0, V v0, K k1, V v1, K k2, V v2);
    static <K, V> Map<K, V> of(K k0, V v0, K k1, V v1, K k2, V v2, K k3, V v3);
    static <K, V> Map<K, V> of(K k0, V v0, K k1, V v1, K k2, V v2, K k3, V v3, K k4, V v4);
    static <K, V> Map<K, V> of(K k0, V v0, K k1, V v1, K k2, V v2, K k3, V v3, K k4, V v4, K k5, V v5);
    static <K, V> Map<K, V> of(K k0, V v0, K k1, V v1, K k2, V v2, K k3, V v3, K k4, V v4, K k5, V v5, K k6, V v6);
    static <K, V> Map<K, V> of(K k0, V v0, K k1, V v1, K k2, V v2, K k3, V v3, K k4, V v4, K k5, V v5, K k6, V v6, K k7, V v7);
    static <K, V> Map<K, V> of(K k0, V v0, K k1, V v1, K k2, V v2, K k3, V v3, K k4, V v4, K k5, V v5, K k6, V v6, K k7, V v7, K k8, V v8);
    static <K, V> Map<K, V> of(K k0, V v0, K k1, V v1, K k2, V v2, K k3, V v3, K k4, V v4, K k5, V v5, K k6, V v6, K k7, V v7, K k8, V v8, K k9, V v9);
    static <K, V> Map<K, V> ofEntries(Map.Entry<? extends K, ? extends V>... x0);
    V put(K k, V v);
    void putAll(Map<? extends K, ? extends V> m);
    default V putIfAbsent(K k, V v);
    V remove(Object k);
    default boolean remove(Object k, Object v);
    int size();
    Collection<V> values();
    default V getOrDefault(Object k, V d);
    default V merge(K k, V v, java.util.function.BiFunction<? super V, ? super V, ? extends V> f);
    default void forEach(java.util.function.BiConsumer<? super K, ? super V> a);
    default V compute(K k, java.util.function.BiFunction<? super K, ? super V, ? extends V> f);
    int size();
    boolean isEmpty();
    boolean containsKey(Object k);
    boolean containsValue(Object k);
    void clear();
    public static interface Entry<K, V> {
        K getKey();
        V getValue();
        V setValue(V v);
    }
}
public interface NavigableMap<K, V> extends SortedMap<K, V> {
}
public interface NavigableSet<E> extends SortedSet<E> {
}
public class NoSuchElementException extends RuntimeException {
    NoSuchElementException(java.lang.String x0);
}
public final class Objects {
    static boolean equals(java.lang.Object x0, java.lang.Object x1);
    static int hash(Object... a);
    static int hashCode(java.lang.Object x0);
    static <T> T requireNonNull(T o);
    static <T> T requireNonNull(T o, String m);
    static <T> T requireNonNullElse(T o, T d);
}
public final class Optional<T> {
    <U> Optional<U> map(java.util.function.Function<? super T, ? extends U> f);
    T orElse(T o);
    static <T> Optional<T> of(T v);
    static <T> Optional<T> empty();
    static <T> Optional<T> ofNullable(T v);
    T get();
    void ifPresent(java.util.function.Consumer<? super T> a);
}
public interface Queue<E> extends Collection<E> {
    boolean offer(E e);
    E poll();
    E peek();
    E remove();
    E element();
}
public class Random implements java.io.Serializable {
}
public interface RandomAccess {
}
public interface Set<E> extends Collection<E> {
    static <E> Set<E> copyOf(Collection<? extends E> x0);
    static <E> Set<E> of();
    static <E> Set<E> of(E e0);
    static <E> Set<E> of(E e0, E e1);
    static <E> Set<E> of(E e0, E e1, E e2);
    static <E> Set<E> of(E e0, E e1, E e2, E e3);
    static <E> Set<E> of(E e0, E e1, E e2, E e3, E e4);
    static <E> Set<E> of(E e0, E e1, E e2, E e3, E e4, E e5);
    static <E> Set<E> of(E e0, E e1, E e2, E e3, E e4, E e5, E e6);
    static <E> Set<E> of(E e0, E e1, E e2, E e3, E e4, E e5, E e6, E e7);
    static <E> Set<E> of(E e0, E e1, E e2, E e3, E e4, E e5, E e6, E e7, E e8);
    static <E> Set<E> of(E e0, E e1, E e2, E e3, E e4, E e5, E e6, E e7, E e8, E e9);
    static <E> Set<E> of(E... a);
}
public interface SortedMap<K, V> extends Map<K, V> {
}
public interface SortedSet<E> extends Set<E> {
}
public abstract class TimeZone implements java.io.Serializable, Cloneable {
    static java.util.TimeZone getTimeZone(java.lang.String x0);
}
public class TreeMap<K, V> extends AbstractMap<K, V> implements java.util.NavigableMap<K, V> {
    public TreeMap();
    public TreeMap(Comparator<? super K> c);
    public TreeMap(Map<? extends K, ? extends V> m);
}
public class TreeSet<E> extends AbstractSet<E> implements NavigableSet<E> {
    public TreeSet();
    public TreeSet(Collection<? extends E> c);
    public TreeSet(Comparator<? super E> c);
    public TreeSet(SortedSet<E> s);
    public boolean add(E e);
}
public final class UUID implements java.io.Serializable, Comparable<UUID> {
    static java.util.UUID fromString(java.lang.String x0);
    public int compareTo(UUID u);
}
public class WeakHashMap<K, V> extends AbstractMap<K, V> implements Map<K, V> {
    public WeakHashMap();
}
")
("java.util.concurrent" "
public interface Callable<V> {
    V call();
}
public class ConcurrentHashMap<K, V> extends java.util.AbstractMap<K, V> implements java.util.concurrent.ConcurrentMap<K, V>, java.io.Serializable {
    static <K> ConcurrentHashMap.KeySetView<K, Boolean> newKeySet();
    public ConcurrentHashMap();
    public ConcurrentHashMap(int n);
    public V get(Object k);
    public static final class KeySetView<K, V> extends java.util.AbstractCollection<K> implements java.util.Set<K> {
    }
}
public class ConcurrentLinkedQueue<E> extends java.util.AbstractCollection<E> implements java.util.Queue<E> {
    public ConcurrentLinkedQueue();
    public boolean add(E e);
    public E poll();
    public boolean offer(E e);
    public E peek();
}
public interface ConcurrentMap<K, V> extends java.util.Map<K, V> {
}
public class CopyOnWriteArrayList<E> implements java.util.List<E>, java.util.RandomAccess, Cloneable, java.io.Serializable {
    public CopyOnWriteArrayList();
    public CopyOnWriteArrayList(java.util.Collection<? extends E> c);
    public boolean add(E e);
    public E get(int i);
    public boolean addIfAbsent(E e);
}
public interface Executor {
    void execute(Runnable r);
}
public interface ExecutorService extends Executor, AutoCloseable {
    void execute(java.lang.Runnable x0);
    void shutdown();
    java.util.concurrent.Future<?> submit(Runnable r);
    <T> Future<T> submit(java.util.concurrent.Callable<T> c);
}
public class Executors {
    static java.util.concurrent.ExecutorService newCachedThreadPool(java.util.concurrent.ThreadFactory x0);
    static java.util.concurrent.ExecutorService newSingleThreadExecutor(java.util.concurrent.ThreadFactory x0);
}
public interface Future<V> {
    V get();
    boolean cancel(boolean b);
    boolean isDone();
}
public class FutureTask<V> implements RunnableFuture<V> {
    public FutureTask(Callable<V> c);
    public FutureTask(Runnable r, V v);
    public V get();
    public V get(long t, TimeUnit u);
    protected void set(V v);
}
public interface RunnableFuture<V> extends Runnable, Future<V> {
}
public interface ThreadFactory {
    Thread newThread(Runnable r);
}
public enum TimeUnit {
    MILLISECONDS, SECONDS, MICROSECONDS, NANOSECONDS, MINUTES, HOURS, DAYS;
}
")
("java.util.concurrent.atomic" "
public class AtomicBoolean implements java.io.Serializable {
    AtomicBoolean();
    boolean compareAndSet(boolean x0, boolean x1);
    boolean get();
    void set(boolean x0);
}
public class AtomicInteger extends Number implements java.io.Serializable {
    AtomicInteger(int x0);
    int getAndIncrement();
}
")
("java.util.concurrent.locks" "
public interface Lock {
    void lock();
    void unlock();
}
public class ReentrantLock implements Lock, java.io.Serializable {
    ReentrantLock(boolean x0);
    boolean isHeldByCurrentThread();
    boolean isLocked();
    void lock();
    void unlock();
}
")
("java.util.function" "
public interface BiConsumer<T, U> {
    void accept(T t, U u);
}
public interface BiFunction<T, U, R> {
    R apply(T t, U u);
}
public interface Consumer<T> {
    void accept(T t);
}
public interface DoubleUnaryOperator {
    double applyAsDouble(double d);
}
public interface Function<T, R> {
    R apply(T t);
}
public interface IntConsumer {
    void accept(int v);
}
public interface IntFunction<R> {
    R apply(int v);
}
public interface IntPredicate {
    boolean test(int v);
}
public interface LongFunction<R> {
    R apply(long v);
}
public interface Predicate<T> {
    boolean test(T t);
}
public interface Supplier<T> {
    T get();
}
public interface ToIntFunction<T> {
    int applyAsInt(T v);
}
")
("java.util.regex" "
public final class Matcher {
    int end();
    boolean find();
    java.lang.String group();
    java.lang.String group(int x0);
    int start();
}
public final class Pattern implements java.io.Serializable {
    static int CASE_INSENSITIVE;
    static java.util.regex.Pattern compile(java.lang.String x0);
    static java.util.regex.Pattern compile(java.lang.String x0, int x1);
    java.util.regex.Matcher matcher(java.lang.CharSequence x0);
}
")
("java.util.stream" "
public interface IntStream {
    boolean allMatch(java.util.function.IntPredicate x0);
    java.util.stream.IntStream distinct();
    java.util.stream.IntStream filter(java.util.function.IntPredicate x0);
    int[] toArray();
}
public interface Stream<T> {
    java.util.Optional<T> findFirst();
    java.util.stream.IntStream mapToInt(java.util.function.ToIntFunction<? super T> x0);
    static <T> Stream<T> of(T t);
    static <T> Stream<T> of(T... a);
    Stream<T> skip(long n);
    Object[] toArray();
    <A> A[] toArray(java.util.function.IntFunction<A[]> g);
    Stream<T> filter(java.util.function.Predicate<? super T> p);
    <R> Stream<R> map(java.util.function.Function<? super T, ? extends R> f);
    void forEach(java.util.function.Consumer<? super T> a);
}
")
("java.util.zip" "
public class Deflater {
    static int BEST_COMPRESSION;
    Deflater(int x0);
    int deflate(byte[] x0);
    void end();
    void finish();
    boolean finished();
    void setInput(byte[] x0);
}
public class ZipEntry implements Cloneable {
    boolean isDirectory();
}
public class ZipFile implements java.io.Closeable {
    ZipFile(java.lang.String x0);
    java.util.zip.ZipEntry getEntry(java.lang.String x0);
    java.lang.String getName();
}
")
("javax.crypto" "
public class Cipher {
}
public final class Mac implements Cloneable {
}
")
("javax.net" "
public abstract class SocketFactory {
}
")
("javax.net.ssl" "
public interface HostnameVerifier {
    boolean verify(String h, SSLSession s);
}
public abstract class HttpsURLConnection extends java.net.HttpURLConnection {
    void setHostnameVerifier(javax.net.ssl.HostnameVerifier x0);
}
public interface KeyManager {
}
public class KeyManagerFactory {
    static java.lang.String getDefaultAlgorithm();
    static javax.net.ssl.KeyManagerFactory getInstance(java.lang.String x0);
    javax.net.ssl.KeyManager[] getKeyManagers();
    void init(java.security.KeyStore x0, char[] x1);
}
public class SSLContext {
    static javax.net.ssl.SSLContext getInstance(java.lang.String x0);
    javax.net.ssl.SSLSocketFactory getSocketFactory();
    void init(javax.net.ssl.KeyManager[] x0, javax.net.ssl.TrustManager[] x1, java.security.SecureRandom x2);
}
public class SSLException extends java.io.IOException {
    SSLException(java.lang.String x0);
}
public interface SSLSession {
    java.security.cert.Certificate[] getPeerCertificates();
}
public abstract class SSLSocket extends java.net.Socket {
    void bind(java.net.SocketAddress x0);
    void connect(java.net.SocketAddress x0, int x1);
    javax.net.ssl.SSLSession getSession();
    void setSoTimeout(int x0);
}
public abstract class SSLSocketFactory extends javax.net.SocketFactory {
    java.net.Socket createSocket();
    java.net.Socket createSocket(java.net.Socket x0, java.lang.String x1, int x2, boolean x3);
    static javax.net.SocketFactory getDefault();
}
public interface TrustManager {
}
public class TrustManagerFactory {
    static java.lang.String getDefaultAlgorithm();
    static javax.net.ssl.TrustManagerFactory getInstance(java.lang.String x0);
    javax.net.ssl.TrustManager[] getTrustManagers();
    void init(java.security.KeyStore x0);
}
public abstract class X509ExtendedTrustManager implements X509TrustManager {
}
public interface X509TrustManager extends TrustManager {
    void checkServerTrusted(java.security.cert.X509Certificate[] x0, java.lang.String x1);
}
")
("javax.security.auth.x500" "
public final class X500Principal implements java.security.Principal, java.io.Serializable {
    X500Principal(java.lang.String x0);
    java.lang.String getName();
}
")
("javax.xml.parsers" "
public abstract class DocumentBuilder {
    org.w3c.dom.Document parse(java.io.File x0);
}
public abstract class DocumentBuilderFactory {
    javax.xml.parsers.DocumentBuilder newDocumentBuilder();
    static javax.xml.parsers.DocumentBuilderFactory newInstance();
    void setExpandEntityReferences(boolean x0);
}
")
("javax.xml.stream" "
public interface Location {
    int getColumnNumber();
    int getLineNumber();
}
public class XMLInputFactory {
    static java.lang.String IS_COALESCING;
    static java.lang.String IS_NAMESPACE_AWARE;
    static java.lang.String IS_REPLACING_ENTITY_REFERENCES;
    static java.lang.String IS_SUPPORTING_EXTERNAL_ENTITIES;
    javax.xml.stream.XMLStreamReader createXMLStreamReader(java.io.InputStream x0);
    javax.xml.stream.XMLStreamReader createXMLStreamReader(java.io.InputStream x0, java.lang.String x1);
    javax.xml.stream.XMLStreamReader createXMLStreamReader(java.io.Reader x0);
    static javax.xml.stream.XMLInputFactory newFactory();
    void setProperty(java.lang.String x0, java.lang.Object x1);
}
public interface XMLStreamConstants {
    int START_ELEMENT = 1;
    int END_ELEMENT = 2;
    int PROCESSING_INSTRUCTION = 3;
    int CHARACTERS = 4;
    int COMMENT = 5;
    int SPACE = 6;
    int START_DOCUMENT = 7;
    int END_DOCUMENT = 8;
    int ENTITY_REFERENCE = 9;
    int ATTRIBUTE = 10;
    int DTD = 11;
    int CDATA = 12;
}
public class XMLStreamException extends Exception {
    java.lang.String getMessage();
}
public interface XMLStreamReader extends XMLStreamConstants {
    int getAttributeCount();
    java.lang.String getAttributeLocalName(int x0);
    java.lang.String getAttributeNamespace(int x0);
    java.lang.String getAttributePrefix(int x0);
    java.lang.String getAttributeValue(int x0);
    java.lang.String getEncoding();
    java.lang.String getLocalName();
    javax.xml.stream.Location getLocation();
    int getNamespaceCount();
    java.lang.String getNamespacePrefix(int x0);
    java.lang.String getNamespaceURI();
    java.lang.String getNamespaceURI(int x0);
    java.lang.String getNamespaceURI(java.lang.String x0);
    java.lang.String getPrefix();
    java.lang.String getText();
    boolean hasNext();
    int next();
}
")
("org.w3c.dom" "
public interface Document extends Node {
    org.w3c.dom.Element getDocumentElement();
}
public interface Element extends Node {
    java.lang.String getAttribute(java.lang.String x0);
    org.w3c.dom.Node getFirstChild();
    java.lang.String getTagName();
    java.lang.String getTextContent();
}
public interface Node {
    org.w3c.dom.Node getNextSibling();
    short ELEMENT_NODE = 1;
    short TEXT_NODE = 3;
}
")
("org.xml.sax" "
public interface XMLReader {
}
")
("sun.misc" "
public final class Unsafe {
    int arrayBaseOffset(java.lang.Class<?> x0);
    void copyMemory(java.lang.Object x0, long x1, java.lang.Object x2, long x3, long x4);
    byte getByte(long x0);
    int getInt(long x0);
    long getLong(long x0);
    short getShort(long x0);
    void putByte(long x0, byte x1);
    void putInt(long x0, int x1);
    void putLong(long x0, long x1);
    void putShort(long x0, short x1);
}
")
))
