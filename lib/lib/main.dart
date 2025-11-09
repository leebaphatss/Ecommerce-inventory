import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:provider/provider.dart';
import 'package:dio/dio.dart'; // SỬ DỤNG DIO
import 'package:dio_cookie_manager/dio_cookie_manager.dart'; // SỬ DỤNG COOKIE MANAGER
import 'package:cookie_jar/cookie_jar.dart'; // SỬ DỤNG COOKIE JAR

// -----------------------------------------------------------------------------
// 1. CẤU HÌNH VÀ DATA MODELS
// -----------------------------------------------------------------------------

// URL cơ sở của API Flask.
const String _baseUrl = 'http://192.168.36.108:5000/api';
// LƯU Ý: Đảm bảo IP này chính xác với máy chủ Flask của bạn

// Khởi tạo Dio client và CookieManager
final Dio _dio = Dio(BaseOptions(baseUrl: _baseUrl));
final CookieJar _cookieJar = CookieJar();

// Khởi tạo DioClient để quản lý session cookie
class DioClient {
  static final DioClient _instance = DioClient._internal();
  factory DioClient() => _instance;

  DioClient._internal() {
    // Thêm CookieManager vào interceptors
    _dio.interceptors.add(CookieManager(_cookieJar));
  }

  Dio get dio => _dio;
}


class User {
  final int id;
  final String username;
  final String email;
  final bool isAdmin; 

  User({required this.id, required this.username, required this.email, required this.isAdmin});

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'],
      username: json['username'],
      email: json['email'],
      isAdmin: json['is_admin'] as bool? ?? false,
    );
  }
}

class Category {
  final int id;
  final String name;

  Category({required this.id, required this.name});

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: json['id'] as int,
      name: json['name'] as String,
    );
  }
}

class Product {
  final int id;
  final String name;
  final String description;
  final double price;
  final int stock;
  final int createdBy;
  final int categoryId;
  final String categoryName;

  Product({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.stock,
    required this.createdBy,
    required this.categoryId,
    required this.categoryName,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    // Xử lý kiểu dữ liệu an toàn để tránh lỗi parsing
    return Product(
      id: (json['id'] as int?) ?? 0,
      name: json['name'] ?? 'No Name',
      description: json['description'] ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0.0, 
      stock: (json['stock'] as int?) ?? 0, 
      createdBy: (json['created_by'] as int?) ?? 0,
      categoryId: (json['category_id'] as int?) ?? 0,
      // 🌟 ĐÃ CẬP NHẬT CHUỖI MẶC ĐỊNH
      categoryName: json['category_name'] ?? 'Không thuộc sản phẩm nào', 
    );
  }
}

// -----------------------------------------------------------------------------
// 2. STATE MANAGEMENT (AuthProvider)
// -----------------------------------------------------------------------------

class AuthProvider extends ChangeNotifier {
  User? _currentUser;
  bool _isLoading = false;

  User? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isAdmin => _currentUser?.isAdmin ?? false; 
  bool get isLoading => _isLoading;

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void setUser(User? user) {
    _currentUser = user;
    notifyListeners();
  }
  
  Future<void> checkAuthStatus() async {
    setLoading(true);
    try {
      final response = await DioClient().dio.get('/profile');

      if (response.statusCode == 200) {
        final data = response.data;
        setUser(User.fromJson(data['user']));
      } else {
        setUser(null);
      }
    } on DioException {
      setUser(null);
    } finally {
      setLoading(false);
    }
  }

  Future<String?> login(String username, String password) async {
    setLoading(true);
    try {
      final response = await DioClient().dio.post(
        '/login',
        data: {'username': username, 'password': password},
      );

      if (response.statusCode == 200) {
        final data = response.data;
        setUser(User.fromJson(data['user']));
        return null; 
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
          return e.response?.data['message'] ?? 'Tên người dùng hoặc mật khẩu không đúng.';
      }
      return 'Lỗi kết nối: Không thể kết nối đến máy chủ API.';
    } finally {
      setLoading(false);
    }
    return 'Lỗi đăng nhập không xác định.';
  }

  Future<void> logout() async {
    setLoading(true);
    try {
      await DioClient().dio.post('/logout'); 
      _cookieJar.deleteAll();
      setUser(null);
    } on DioException {
      setUser(null);
    } finally {
      setLoading(false);
    }
  }

  Future<String?> register(String username, String email, String password) async {
    setLoading(true);
    try {
      final response = await DioClient().dio.post(
        '/register',
        data: {
          'username': username,
          'email': email,
          'password': password,
        },
      );

      if (response.statusCode == 201) {
        return null; 
      }
    } on DioException catch (e) {
      if (e.response != null) {
          return e.response?.data['message'] ?? 'Lỗi đăng ký không xác định (Mã: ${e.response!.statusCode})';
      }
      return 'Lỗi kết nối: Không thể kết nối đến máy chủ API.';
    } finally {
      setLoading(false);
    }
    return 'Lỗi đăng ký không xác định.';
  }
}

// -----------------------------------------------------------------------------
// 3. STATE MANAGEMENT (CategoryProvider)
// -----------------------------------------------------------------------------

class CategoryProvider extends ChangeNotifier {
  List<Category> _categories = [];
  bool _isLoading = false;

  List<Category> get categories => _categories;
  bool get isLoading => _isLoading;

  CategoryProvider() {
    fetchCategories();
  }

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  Future<void> fetchCategories() async {
    setLoading(true);
    try {
      final response = await DioClient().dio.get('/categories');

      if (response.statusCode == 200) {
        final List<dynamic> data = response.data;
        _categories = data.map((json) => Category.fromJson(json)).toList();
      } else {
        _categories = [];
      }
    } on DioException {
      _categories = [];
    } finally {
      setLoading(false);
    }
  }

  Future<String?> createCategory(String name) async {
    try {
      final response = await DioClient().dio.post(
        '/categories',
        data: {'name': name},
      );

      if (response.statusCode == 201) {
        await fetchCategories();
        return null;
      }
    } on DioException catch (e) {
      if (e.response != null) {
          return 'Lỗi Server (${e.response!.statusCode}): ${e.response!.data['message']}';
      }
      return 'Lỗi kết nối hoặc hệ thống.';
    }
    return 'Lỗi không xác định.';
  }

  Future<String?> updateCategory(int id, String name) async {
    try {
      final response = await DioClient().dio.put(
        '/categories/$id',
        data: {'name': name},
      );

      if (response.statusCode == 200) {
        await fetchCategories();
        return null;
      }
    } on DioException catch (e) {
      if (e.response != null) {
          return 'Lỗi Server (${e.response!.statusCode}): ${e.response!.data['message']}';
      }
      return 'Lỗi kết nối hoặc hệ thống.';
    }
    return 'Lỗi không xác định.';
  }

  Future<String?> deleteCategory(int id) async {
    try {
      final response = await DioClient().dio.delete('/categories/$id');

      if (response.statusCode == 200) {
        await fetchCategories();
        return null;
      }
    } on DioException catch (e) {
      if (e.response != null) {
          return 'Lỗi Server (${e.response!.statusCode}): ${e.response!.data['message']}';
      }
      return 'Lỗi kết nối hoặc hệ thống.';
    }
    return 'Lỗi không xác định.';
  }
}


// -----------------------------------------------------------------------------
// 4. WIDGETS CHÍNH
// -----------------------------------------------------------------------------

void main() {
  DioClient(); 
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (context) => AuthProvider()..checkAuthStatus(),
        ),
        ChangeNotifierProvider(
          create: (context) => CategoryProvider(),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flask-Flutter API',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: Consumer<AuthProvider>(
        builder: (context, auth, child) {
          if (auth.isLoading) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator(color: Colors.blue)),
            );
          }
          if (auth.isAuthenticated) {
            return ChangeNotifierProvider(
              create: (_) => ProductProvider(auth.currentUser!.id, auth.isAdmin),
              child: const HomeScreen(),
            );
          } else {
            return const AuthScreen();
          }
        },
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 5. MÀN HÌNH ĐĂNG KÝ/ĐĂNG NHẬP (AuthScreen)
// -----------------------------------------------------------------------------

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLogin = true;

  void _showSnackBar(String message, {Color color = Colors.red}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _submit() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    String? errorMessage;

    if (_isLogin) {
      errorMessage = await authProvider.login(
        _usernameController.text,
        _passwordController.text,
      );
    } else {
      errorMessage = await authProvider.register(
        _usernameController.text,
        _emailController.text,
        _passwordController.text,
      );
      if (errorMessage == null) {
        _showSnackBar('Đăng ký thành công! Vui lòng đăng nhập.', color: Colors.green);
        setState(() {
          _isLogin = true; 
          _emailController.clear();
        });
        return;
      }
    }

    if (errorMessage != null) {
      _showSnackBar(errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isLogin ? 'Đăng Nhập Hệ Thống' : 'Đăng Ký Tài Khoản'),
        backgroundColor: Colors.blueGrey,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                'QUẢN LÝ DHP',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.blueGrey),
              ),
              const SizedBox(height: 30),
              TextField(
                controller: _usernameController,
                decoration: const InputDecoration(
                  labelText: 'Tên người dùng',
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                  prefixIcon: Icon(Icons.person),
                ),
              ),
              const SizedBox(height: 15),
              if (!_isLogin)
                Column(
                  children: [
                    TextField(
                      controller: _emailController,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                        prefixIcon: Icon(Icons.email),
                      ),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 15),
                  ],
                ),
              TextField(
                controller: _passwordController,
                decoration: const InputDecoration(
                  labelText: 'Mật khẩu',
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                  prefixIcon: Icon(Icons.lock),
                ),
                obscureText: true,
              ),
              const SizedBox(height: 30),
              if (Provider.of<AuthProvider>(context).isLoading)
                const Center(child: CircularProgressIndicator())
              else
                ElevatedButton(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueGrey,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Text(_isLogin ? 'ĐĂNG NHẬP' : 'ĐĂNG KÝ', style: const TextStyle(fontSize: 18, color: Colors.white)),
                ),
              const SizedBox(height: 15),
              TextButton(
                onPressed: () {
                  setState(() {
                    _isLogin = !_isLogin;
                    _usernameController.clear();
                    _emailController.clear();
                    _passwordController.clear();
                  });
                },
                child: Text(
                  _isLogin
                      ? 'Chưa có tài khoản? Đăng ký ngay!'
                      : 'Đã có tài khoản? Đăng nhập!',
                  style: const TextStyle(color: Colors.blueGrey),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 6. MÀN HÌNH CHÍNH (HomeScreen)
// -----------------------------------------------------------------------------

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  late final List<Widget> _widgetOptions;

  @override
  void initState() {
    super.initState();
    final isAdmin = Provider.of<AuthProvider>(context, listen: false).isAdmin;
    _widgetOptions = <Widget>[
      const ProductListScreen(),
      if (isAdmin) const CategoryScreen(),
      const UserProfileScreen(),
    ];
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  List<BottomNavigationBarItem> _getBottomNavItems(bool isAdmin) {
    List<BottomNavigationBarItem> items = [
      const BottomNavigationBarItem(
        icon: Icon(Icons.shopping_bag),
        label: 'Sản Phẩm',
      ),
    ];
    if (isAdmin) {
      items.add(const BottomNavigationBarItem(
        icon: Icon(Icons.category),
        label: 'Danh Mục',
      ));
    }
    items.add(const BottomNavigationBarItem(
      icon: Icon(Icons.person),
      label: 'Cá Nhân',
    ));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = Provider.of<AuthProvider>(context).isAdmin;

    return Scaffold(
      appBar: AppBar(
        title: Text('QUẢN LÝ DHP ${isAdmin ? '(ADMIN)' : '(USER)'}'),
        backgroundColor: Colors.blueGrey,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.exit_to_app),
            onPressed: () => Provider.of<AuthProvider>(context, listen: false).logout(),
            tooltip: 'Đăng xuất',
          ),
        ],
      ),
      body: _widgetOptions.elementAt(_selectedIndex),
      bottomNavigationBar: BottomNavigationBar(
        items: _getBottomNavItems(isAdmin),
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.blueGrey,
        unselectedItemColor: Colors.grey,
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 7. MÀN HÌNH SẢN PHẨM (ProductListScreen & ProductProvider)
// -----------------------------------------------------------------------------

class ProductProvider extends ChangeNotifier {
  List<Product> _products = [];
  bool _isLoading = false;
  final int currentUserId;
  final bool isAdmin; 

  List<Product> get products => _products;
  bool get isLoading => _isLoading;

  ProductProvider(this.currentUserId, this.isAdmin) {
    fetchProducts();
  }

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  Future<void> fetchProducts() async {
    setLoading(true);
    try {
      final response = await DioClient().dio.get('/products');

      if (response.statusCode == 200) {
        final List<dynamic> data = response.data;
        
        _products = data.map((json) => Product.fromJson(json)).toList();
      } else {
        _products = [];
      }
    } on DioException {
      _products = [];
    } finally {
      setLoading(false);
    }
  }

  Future<String?> createProduct(Product product) async {
    final Map<String, dynamic> requestBody = {
        'name': product.name,
        'description': product.description,
        'price': product.price,
        'stock': product.stock,
        'category_id': product.categoryId,
    };
    
    try {
        final response = await DioClient().dio.post(
            '/products', 
            data: requestBody, 
        );

        if (response.statusCode == 201) {
            fetchProducts(); 
            return null;
        } 
    } on DioException catch (e) {
      if (e.response != null) {
          return 'Lỗi Server (${e.response!.statusCode}): ${e.response!.data['message']}'; 
      }
      return 'Lỗi kết nối hoặc hệ thống.';
    }
    return 'Lỗi không xác định.';
  }

  Future<String?> updateProduct(Product product) async {
    final Map<String, dynamic> requestBody = {
        'name': product.name,
        'description': product.description,
        'price': product.price,
        'stock': product.stock,
        'category_id': product.categoryId,
    };
    
    try {
        final response = await DioClient().dio.put(
            '/products/${product.id}',
            data: requestBody,
        );

        if (response.statusCode == 200) {
            fetchProducts();
            return null;
        } 
    } on DioException catch (e) {
      if (e.response != null) {
          return 'Lỗi Server (${e.response!.statusCode}): ${e.response!.data['message']}';
      }
      return 'Lỗi kết nối hoặc hệ thống.';
    }
    return 'Lỗi không xác định.';
  }

  Future<String?> deleteProduct(int productId) async {
    try {
        final response = await DioClient().dio.delete(
            '/products/$productId',
        );

        if (response.statusCode == 200) {
            fetchProducts();
            return null;
        } 
    } on DioException catch (e) {
      if (e.response != null) {
          return 'Lỗi Server (${e.response!.statusCode}): ${e.response!.data['message']}';
      }
      return 'Lỗi kết nối hoặc hệ thống.';
    }
    return 'Lỗi không xác định.';
  }
}

class ProductListScreen extends StatelessWidget {
  const ProductListScreen({super.key});

  // WIDGET CON CHỨA CHI TIẾT SẢN PHẨM (ĐỂ DÙNG LẠI)
  Widget _buildProductDetails(BuildContext context, Product product, ProductProvider provider, bool isAdmin) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        title: Text(
          product.name, 
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.blueGrey),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Danh mục: ${product.categoryName}', 
              style: TextStyle(color: Colors.indigo[400], fontStyle: FontStyle.italic)),
            const SizedBox(height: 4),
            Text(product.description, style: TextStyle(color: Colors.grey[700])),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.monetization_on, size: 16, color: Colors.green),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Giá: ${product.price.toStringAsFixed(0)} VNĐ',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.inventory, size: 16, color: Colors.orange),
                const SizedBox(width: 4),
                Text(
                  'SL: ${product.stock}',
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ],
        ),
        trailing: isAdmin
            ? SizedBox(
                width: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit, size: 20, color: Colors.blue),
                      onPressed: () => _showProductEditDialog(context, provider, product: product),
                      padding: const EdgeInsets.all(8),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                      onPressed: () => _confirmDelete(context, provider, product),
                      padding: const EdgeInsets.all(8),
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              )
            : null,
        isThreeLine: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final productProvider = Provider.of<ProductProvider>(context);
    final isAdmin = productProvider.isAdmin;
    final products = productProvider.products;
    
    // LOGIC NHÓM SẢN PHẨM THEO DANH MỤC (categoryName)
    final Map<String, List<Product>> groupedProducts = {};
    for (var product in products) {
      final category = product.categoryName;
      if (!groupedProducts.containsKey(category)) {
        groupedProducts[category] = [];
      }
      groupedProducts[category]!.add(product);
    }
    
    // Sắp xếp danh sách category
    final sortedCategories = groupedProducts.keys.toList();
    
    // 🌟 LOGIC ĐẶT DANH MỤC MẶC ĐỊNH LÊN ĐẦU
    const defaultCategory = 'Không thuộc sản phẩm nào';
    if (sortedCategories.contains(defaultCategory)) {
        sortedCategories.remove(defaultCategory);
        sortedCategories.sort(); // Sắp xếp các danh mục khác
        sortedCategories.insert(0, defaultCategory); // Đặt danh mục mặc định lên đầu
    } else {
        sortedCategories.sort();
    }


    return Scaffold(
      floatingActionButton: isAdmin
        ? FloatingActionButton.extended(
            onPressed: () => _showProductEditDialog(context, productProvider),
            label: const Text('Thêm Sản Phẩm'),
            icon: const Icon(Icons.add),
            backgroundColor: Colors.blueGrey,
            foregroundColor: Colors.white,
          )
        : null,
      body: RefreshIndicator(
        onRefresh: productProvider.fetchProducts,
        color: Colors.blueGrey,
        child: productProvider.isLoading
            ? const Center(child: CircularProgressIndicator(color: Colors.blueGrey))
            : groupedProducts.isEmpty
                ? const Center(child: Text("Không có sản phẩm nào.", style: TextStyle(color: Colors.grey)))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8.0, 8.0, 8.0, 80.0),
                    itemCount: sortedCategories.length,
                    itemBuilder: (context, index) {
                      final categoryName = sortedCategories[index];
                      final categoryProducts = groupedProducts[categoryName]!;
                      
                      // HIỂN THỊ MỖI DANH MỤC DƯỚI DẠNG EXPANSION TILE
                      return Card(
                        elevation: 2,
                        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                        child: ExpansionTile(
                          title: Text(
                            '$categoryName (${categoryProducts.length})',
                            style: TextStyle(fontWeight: FontWeight.bold, 
                                  color: categoryName == defaultCategory ? Colors.redAccent : Colors.indigo), // Đổi màu cho danh mục mặc định
                          ),
                          initiallyExpanded: categoryName == defaultCategory, // Mở mặc định cho danh mục 'Không thuộc sản phẩm nào'
                          children: categoryProducts.map((product) {
                            // Gọi widget con để hiển thị chi tiết sản phẩm
                            return _buildProductDetails(context, product, productProvider, isAdmin);
                          }).toList(),
                        ),
                      );
                    },
                  ),
      ),
    );
  }

  void _showSnackBar(BuildContext context, String message, {Color color = Colors.red}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _confirmDelete(BuildContext context, ProductProvider provider, Product product) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận Xóa'),
        content: Text('Bạn có chắc chắn muốn xóa sản phẩm "${product.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final errorMessage = await provider.deleteProduct(product.id);
              _showSnackBar(
                context,
                errorMessage ?? 'Xóa sản phẩm thành công!',
                color: errorMessage == null ? Colors.green : Colors.red,
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Xóa', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showProductEditDialog(BuildContext context, ProductProvider provider, {Product? product}) {
    final isEditing = product != null;
    final nameController = TextEditingController(text: product?.name);
    final descriptionController = TextEditingController(text: product?.description);
    final priceController = TextEditingController(text: product?.price.toString());
    final stockController = TextEditingController(text: product?.stock.toString());
    
    final categoryProvider = Provider.of<CategoryProvider>(context, listen: false);
    
    final selectedCategoryId = ValueNotifier<int?>(isEditing ? product!.categoryId : null);

    if (!isEditing && categoryProvider.categories.isNotEmpty) {
      selectedCategoryId.value = categoryProvider.categories.first.id;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEditing ? 'Sửa Sản Phẩm' : 'Tạo Sản Phẩm Mới'),
        content: SingleChildScrollView(
          child: ListenableBuilder(
            listenable: categoryProvider,
            builder: (context, child) {
              if (categoryProvider.isLoading) {
                return const Center(child: CircularProgressIndicator());
              }
              
              if (categoryProvider.categories.isEmpty) {
                return const Text('Chưa có danh mục nào. Vui lòng tạo danh mục trước.', style: TextStyle(color: Colors.red));
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController, 
                    decoration: const InputDecoration(labelText: 'Tên Sản Phẩm', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  ValueListenableBuilder<int?>(
                    valueListenable: selectedCategoryId,
                    builder: (context, currentId, child) {
                      return DropdownButtonFormField<int>(
                        decoration: const InputDecoration(
                          labelText: 'Danh mục',
                          border: OutlineInputBorder(),
                        ),
                        value: currentId,
                        items: categoryProvider.categories.map((category) {
                          return DropdownMenuItem<int>(
                            value: category.id,
                            child: Text(category.name),
                          );
                        }).toList(),
                        onChanged: (int? newValue) {
                          selectedCategoryId.value = newValue;
                        },
                        isExpanded: true,
                        validator: (value) => value == null ? 'Vui lòng chọn danh mục' : null,
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descriptionController, 
                    decoration: const InputDecoration(labelText: 'Mô tả', border: OutlineInputBorder()),
                    maxLines: 3,
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: priceController, 
                    decoration: const InputDecoration(labelText: 'Giá', border: OutlineInputBorder()), 
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: stockController, 
                    decoration: const InputDecoration(labelText: 'Số lượng tồn', border: OutlineInputBorder()), 
                    keyboardType: TextInputType.number,
                  ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.isEmpty || priceController.text.isEmpty || stockController.text.isEmpty || selectedCategoryId.value == null) {
                _showSnackBar(context, 'Vui lòng nhập đầy đủ Tên, Giá, Số lượng và Danh mục.', color: Colors.orange);
                return;
              }
              
              Navigator.of(ctx).pop();
              
              final selectedCategory = categoryProvider.categories.firstWhere((c) => c.id == selectedCategoryId.value);
              
              final newProduct = Product(
                id: product?.id ?? 0,
                name: nameController.text,
                description: descriptionController.text.isEmpty ? 'Không có mô tả' : descriptionController.text,
                price: double.tryParse(priceController.text) ?? 0.0,
                stock: int.tryParse(stockController.text) ?? 0,
                createdBy: product?.createdBy ?? provider.currentUserId,
                categoryId: selectedCategoryId.value!,
                categoryName: selectedCategory.name, 
              );

              String? errorMessage;
              if (isEditing) {
                errorMessage = await provider.updateProduct(newProduct);
              } else {
                errorMessage = await provider.createProduct(newProduct);
              }

              _showSnackBar(
                context,
                errorMessage ?? (isEditing ? 'Cập nhật thành công!' : 'Tạo sản phẩm thành công!'),
                color: errorMessage == null ? Colors.green : Colors.red,
              );
            },
            child: Text(isEditing ? 'Lưu' : 'Tạo'),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 8. MÀN HÌNH DANH MỤC (CategoryScreen)
// -----------------------------------------------------------------------------

class CategoryScreen extends StatelessWidget {
  const CategoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final categoryProvider = Provider.of<CategoryProvider>(context);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCategoryEditDialog(context, categoryProvider),
        label: const Text('Thêm Danh Mục'),
        icon: const Icon(Icons.add),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
      ),
      body: RefreshIndicator(
        onRefresh: categoryProvider.fetchCategories,
        color: Colors.indigo,
        child: categoryProvider.isLoading
            ? const Center(child: CircularProgressIndicator(color: Colors.indigo))
            : categoryProvider.categories.isEmpty
                ? const Center(child: Text("Không có danh mục nào.", style: TextStyle(color: Colors.grey)))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8.0, 8.0, 8.0, 80.0),
                    itemCount: categoryProvider.categories.length,
                    itemBuilder: (context, index) {
                      final category = categoryProvider.categories[index];
                      
                      return Card(
                        elevation: 4,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(16),
                          title: Text(
                            category.name, 
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.indigo),
                          ),
                          trailing: SizedBox(
                            width: 96, 
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit, size: 20, color: Colors.blue),
                                  onPressed: () => _showCategoryEditDialog(context, categoryProvider, category: category),
                                  padding: const EdgeInsets.all(8),
                                  constraints: const BoxConstraints(),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                                  onPressed: () => _confirmDelete(context, categoryProvider, category),
                                  padding: const EdgeInsets.all(8),
                                  constraints: const BoxConstraints(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }

  void _showSnackBar(BuildContext context, String message, {Color color = Colors.red}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _confirmDelete(BuildContext context, CategoryProvider provider, Category category) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận Xóa Danh Mục'),
        content: Text('Bạn có chắc chắn muốn xóa danh mục "${category.name}"? Hành động này sẽ xóa các sản phẩm liên quan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final errorMessage = await provider.deleteCategory(category.id);
              _showSnackBar(
                context,
                errorMessage ?? 'Xóa danh mục thành công!',
                color: errorMessage == null ? Colors.green : Colors.red,
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Xóa', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showCategoryEditDialog(BuildContext context, CategoryProvider provider, {Category? category}) {
    final isEditing = category != null;
    final nameController = TextEditingController(text: category?.name);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEditing ? 'Sửa Danh Mục' : 'Tạo Danh Mục Mới'),
        content: SingleChildScrollView(
          child: TextField(
            controller: nameController, 
            decoration: const InputDecoration(labelText: 'Tên Danh Mục', border: OutlineInputBorder()),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.isEmpty) {
                _showSnackBar(context, 'Vui lòng nhập tên danh mục.', color: Colors.orange);
                return;
              }
              
              Navigator.of(ctx).pop();
              
              String? errorMessage;
              if (isEditing) {
                errorMessage = await provider.updateCategory(category!.id, nameController.text);
              } else {
                errorMessage = await provider.createCategory(nameController.text);
              }

              _showSnackBar(
                context,
                errorMessage ?? (isEditing ? 'Cập nhật danh mục thành công!' : 'Tạo danh mục thành công!'),
                color: errorMessage == null ? Colors.green : Colors.red,
              );
            },
            child: Text(isEditing ? 'Lưu' : 'Tạo'),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 9. MÀN HÌNH PROFILE (UserProfileScreen)
// -----------------------------------------------------------------------------

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  late TextEditingController _usernameController;
  late TextEditingController _emailController;
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    final user = Provider.of<AuthProvider>(context, listen: false).currentUser!;
    _usernameController = TextEditingController(text: user.username);
    _emailController = TextEditingController(text: user.email);
  }

  void _showSnackBar(String message, {Color color = Colors.red}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _toggleEdit(User user) {
    if (_isEditing) {
      _usernameController.text = user.username;
      _emailController.text = user.email;
    }
    setState(() {
      _isEditing = !_isEditing;
    });
  }

  Future<void> _updateProfile() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    if (_usernameController.text.isEmpty || _emailController.text.isEmpty) {
      _showSnackBar('Tên người dùng và Email không được để trống.');
      return;
    }

    try {
      final response = await DioClient().dio.put(
        '/profile',
        data: {
          'username': _usernameController.text,
          'email': _emailController.text,
        },
      );

      if (response.statusCode == 200) {
        final data = response.data;
        authProvider.setUser(User.fromJson(data['user']));
        _showSnackBar('Cập nhật Profile thành công!', color: Colors.green);
        setState(() {
          _isEditing = false;
        });
      }
    } on DioException catch (e) {
      if (e.response != null) {
          _showSnackBar('Lỗi: ${e.response!.data['message']}');
      } else {
          _showSnackBar('Lỗi kết nối hoặc hệ thống.');
      }
    }
  }

  Future<void> _deleteProfile() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    try {
      final response = await DioClient().dio.delete('/profile');

      if (response.statusCode == 200) {
        _showSnackBar('Xóa tài khoản thành công.', color: Colors.green);
        authProvider.setUser(null);
      }
    } on DioException catch (e) {
      if (e.response != null) {
          _showSnackBar('Lỗi: ${e.response!.data['message']}');
      } else {
          _showSnackBar('Lỗi kết nối hoặc hệ thống.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, child) {
        final user = auth.currentUser!;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Center(
                child: CircleAvatar(
                  radius: 50,
                  backgroundColor: Colors.blueGrey,
                  child: Icon(Icons.person, size: 60, color: Colors.white),
                ),
              ),
              const SizedBox(height: 30),
              _buildProfileField('ID Người dùng', user.id.toString(), editable: false),
              _buildProfileField('Quyền hạn', user.isAdmin ? 'Admin' : 'User', editable: false), 
              _buildProfileField('Tên người dùng', user.username, controller: _usernameController, editable: _isEditing),
              _buildProfileField('Email', user.email, controller: _emailController, editable: _isEditing),
              const SizedBox(height: 30),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton.icon(
                    icon: Icon(_isEditing ? Icons.close : Icons.edit),
                    label: Text(_isEditing ? 'Hủy' : 'Chỉnh Sửa'),
                    onPressed: () => _toggleEdit(user),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isEditing ? Colors.orange : Colors.blueGrey,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                  ),
                  if (_isEditing)
                    ElevatedButton.icon(
                      icon: const Icon(Icons.save),
                      label: const Text('Lưu'),
                      onPressed: _updateProfile,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 50),
              Center(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.delete_forever, color: Colors.red),
                  label: const Text('Xóa Tài Khoản', style: TextStyle(color: Colors.red)),
                  onPressed: () => showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Xác nhận Xóa'),
                      content: const Text('Bạn có chắc chắn muốn xóa tài khoản này? Hành động này không thể hoàn tác.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Hủy')),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _deleteProfile();
                          },
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                          child: const Text('Xóa', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProfileField(String label, String value, {TextEditingController? controller, bool editable = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 14, color: Colors.grey)),
          if (editable && controller != null)
            TextField(
              controller: controller,
              enabled: editable,
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                fillColor: editable ? Colors.white : Colors.grey[100],
                filled: true,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(5),
                color: Colors.grey[100],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              ),
            ),
          const SizedBox(height: 5),
        ],
      ),
    );
  }
}
