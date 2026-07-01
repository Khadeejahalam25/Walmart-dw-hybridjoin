"""
hybrid_join.py
Implementation of HYBRIDJOIN algorithm for near-real-time Data Warehouse ETL
SQL Server Version
"""

import csv
import threading
import time
import pyodbc
from collections import deque, defaultdict
from datetime import datetime
import getpass

# Configuration Constants
HASH_TABLE_SLOTS = 10000
DISK_PARTITION_SIZE = 500
STREAM_BUFFER_SIZE = 1000

class Node:
    """Doubly-linked list node for the queue"""
    def __init__(self, key):
        self.key = key
        self.prev = None
        self.next = None
        self.hash_entries = []  # References to hash table entries

class HybridJoin:
    """HYBRIDJOIN algorithm implementation"""
    
    def __init__(self, connection_string):
        self.connection_string = connection_string
        self.hash_table = defaultdict(list)  # Multi-map: key -> list of (tuple, node)
        self.queue_head = None
        self.queue_tail = None
        self.stream_buffer = deque(maxlen=STREAM_BUFFER_SIZE)
        self.disk_buffer = []
        self.w = HASH_TABLE_SLOTS  # Available slots
        self.master_data = {}
        self.product_master = {}
        self.running = True
        self.lock = threading.Lock()
        self.conn = None
        
    def connect_db(self):
        """Establish database connection"""
        try:
            self.conn = pyodbc.connect(self.connection_string)
            self.conn.autocommit = False
            print("Database connected successfully!")
            return True
        except Exception as e:
            print(f"Database connection error: {e}")
            return False
    
    def load_master_data(self, customer_file, product_file):
        """Load master data from CSV files"""
        print("Loading master data...")
        
        # Load customer master data
        try:
            with open(customer_file, 'r', encoding='utf-8') as f:
                reader = csv.DictReader(f)
                for row in reader:
                    self.master_data[row['Customer_ID']] = row
        except Exception as e:
            print(f"Error loading customer master data: {e}")
            return False
        
        # Load product master data
        try:
            with open(product_file, 'r', encoding='utf-8') as f:
                reader = csv.DictReader(f)
                for row in reader:
                    self.product_master[row['Product_ID']] = row
        except Exception as e:
            print(f"Error loading product master data: {e}")
            return False
        
        print(f"Loaded {len(self.master_data)} customers and {len(self.product_master)} products")
        return True
    
    def stream_reader_thread(self, transaction_file):
        """Thread to continuously read transactional data into stream buffer"""
        print("Starting stream reader thread...")
        
        try:
            with open(transaction_file, 'r', encoding='utf-8') as f:
                reader = csv.DictReader(f)
                for row in reader:
                    if not self.running:
                        break
                    
                    with self.lock:
                        self.stream_buffer.append(row)
                    
                    # Simulate streaming delay
                    time.sleep(0.001)
        except Exception as e:
            print(f"Error in stream reader: {e}")
        
        print("Stream reader thread completed")
    
    def hash_function(self, key):
        """Hash function to map keys to hash table slots"""
        return hash(key) % HASH_TABLE_SLOTS
    
    def add_to_queue(self, key):
        """Add a key to the queue (FIFO)"""
        node = Node(key)
        
        if self.queue_tail is None:
            self.queue_head = self.queue_tail = node
        else:
            node.prev = self.queue_tail
            self.queue_tail.next = node
            self.queue_tail = node
        
        return node
    
    def remove_from_queue(self, node):
        """Remove a node from the queue"""
        if node.prev:
            node.prev.next = node.next
        else:
            self.queue_head = node.next
        
        if node.next:
            node.next.prev = node.prev
        else:
            self.queue_tail = node.prev
    
    def load_stream_tuples(self):
        """Load tuples from stream buffer to hash table"""
        loaded = 0
        
        with self.lock:
            while self.stream_buffer and loaded < self.w:
                tuple_data = self.stream_buffer.popleft()
                key = tuple_data.get('Customer_ID', None)
                
                if not key:
                    continue  # Skip invalid rows
                
                # Add to queue
                node = self.add_to_queue(key)
                
                # Add to hash table
                self.hash_table[key].append((tuple_data, node))
                node.hash_entries.append((key, len(self.hash_table[key]) - 1))
                
                loaded += 1
        
        self.w -= loaded
        return loaded
    
    def get_disk_partition(self, key):
        """Get a partition of master data based on key"""
        partition = []
        
        if key in self.master_data:
            partition.append(self.master_data[key])
        
        # Add more tuples to reach partition size
        keys = list(self.master_data.keys())
        if key in keys:
            start_idx = keys.index(key)
        else:
            start_idx = 0
        
        for i in range(start_idx, min(start_idx + DISK_PARTITION_SIZE, len(keys))):
            if keys[i] not in [p['Customer_ID'] for p in partition]:
                partition.append(self.master_data[keys[i]])
        
        return partition
    
    def enrich_and_load(self, stream_tuple, master_tuple):
        """Enrich stream data with master data and load to DW"""
        try:
            cursor = self.conn.cursor()
            
            # Get or insert dimension keys
            customer_key = self.get_customer_key(cursor, stream_tuple, master_tuple)
            product_key = self.get_product_key(cursor, stream_tuple)
            date_key = self.get_date_key(cursor, stream_tuple)
            store_key = self.get_store_key(cursor, stream_tuple)
            
            # Safely handle missing or malformed price$
            price_str = self.product_master.get(stream_tuple.get('Product_ID', ''), {}).get('price$', '0')
            try:
                price = float(price_str)
            except (ValueError, TypeError):
                price = 0.0
            
            # Insert into fact table
            cursor.execute("""
                INSERT INTO Fact_Sales 
                (Customer_Key, Product_Key, Date_Key, Store_Key, Transaction_ID, Purchase_Amount, Quantity)
                VALUES (?, ?, ?, ?, ?, ?, ?)
            """, (
                customer_key, product_key, date_key, store_key,
                stream_tuple.get('orderID', ''),
                price,
                int(stream_tuple.get('quantity', 1) or 1)
            ))
            
            self.conn.commit()
            cursor.close()
            
        except Exception as e:
            print(f"Error loading data: {e}")
            self.conn.rollback()
    
    def get_customer_key(self, cursor, stream_tuple, master_tuple):
        """Get or insert customer dimension key with safe Age handling"""
        customer_id = stream_tuple.get('Customer_ID', '')
        if not customer_id:
            return None

        # Check if customer already exists
        cursor.execute("SELECT Customer_Key FROM Dim_Customer WHERE Customer_ID = ?", (customer_id,))
        result = cursor.fetchone()

        if result:
            return result[0]

        # Handle Age safely (e.g. "18-25" → take 18)
        age_val = master_tuple.get('Age', '')
        try:
            if '-' in age_val:
                age_int = int(age_val.split('-')[0])
            else:
                age_int = int(age_val)
        except:
            age_int = 0  # default for invalid

        # Insert new customer
        cursor.execute("""
            INSERT INTO Dim_Customer
            (Customer_ID, Gender, Age, Occupation, City_Category, Stay_In_Current_City_Years, Marital_Status)
            VALUES (?, ?, ?, ?, ?, ?, ?)
        """, (
            customer_id,
            master_tuple.get('Gender', ''),
            age_int,
            master_tuple.get('Occupation', ''),
            master_tuple.get('City_Category', ''),
            int(master_tuple.get('Stay_In_Current_City_Years', 0) or 0),
            int(master_tuple.get('Marital_Status', 0) or 0)
        ))

        cursor.execute("SELECT @@IDENTITY")
        return cursor.fetchone()[0]


    def get_product_key(self, cursor, stream_tuple):
        """Get or insert product dimension key safely handling missing price and correct column names"""
        product_id = stream_tuple.get('Product_ID', '')
        if not product_id:
            return None

        # Check if exists
        cursor.execute("SELECT Product_Key FROM Dim_Product WHERE Product_ID = ?", (product_id,))
        result = cursor.fetchone()
        if result:
            return result[0]

        product_info = self.product_master.get(product_id, {})

        # Safely handle price
        try:
            price_val = float(product_info.get('price$', 0) or 0)
        except:
            price_val = 0.0

        # Insert product
        cursor.execute("""
            INSERT INTO Dim_Product
            (Product_ID, Product_Category, Price, Store_ID, Supplier_ID, Store_Name, Supplier_Name)
            VALUES (?, ?, ?, ?, ?, ?, ?)
        """, (
            product_id,
            product_info.get('Product_Category', ''),
            price_val,
            product_info.get('storeID', ''),
            product_info.get('supplierID', ''),
            product_info.get('storeName', ''),
            product_info.get('supplierName', '')
        ))

        cursor.execute("SELECT @@IDENTITY")
        return cursor.fetchone()[0]


    
    def get_date_key(self, cursor, stream_tuple):
        """Get or insert date dimension key"""
        date_str = stream_tuple.get('date', datetime.now().strftime('%Y-%m-%d'))
        try:
            date_obj = datetime.strptime(date_str, '%Y-%m-%d')
        except:
            date_obj = datetime.now()
        
        cursor.execute("SELECT Date_Key FROM Dim_Date WHERE Full_Date = ?", (date_obj,))
        result = cursor.fetchone()
        
        if result:
            return result[0]
        
        day_of_week = date_obj.strftime('%A')
        is_weekend = 1 if day_of_week in ['Saturday', 'Sunday'] else 0
        month_name = date_obj.strftime('%B')
        
        month = date_obj.month
        if month in [3, 4, 5]:
            season = 'Spring'
        elif month in [6, 7, 8]:
            season = 'Summer'
        elif month in [9, 10, 11]:
            season = 'Fall'
        else:
            season = 'Winter'
        
        cursor.execute("""
            INSERT INTO Dim_Date 
            (Full_Date, Day, Month, Quarter, Year, Day_Of_Week, Is_Weekend, Month_Name, Season)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            date_obj, date_obj.day, date_obj.month, 
            (date_obj.month - 1) // 3 + 1, date_obj.year,
            day_of_week, is_weekend, month_name, season
        ))
        
        cursor.execute("SELECT @@IDENTITY")
        return cursor.fetchone()[0]
    
    def get_store_key(self, cursor, stream_tuple):
        """Get or insert store dimension key"""
        product_id = stream_tuple.get('Product_ID', '')
        if product_id:
            product_info = self.product_master.get(product_id, {})
            store_id = product_info.get('storeID', 'STORE001')
            store_name = product_info.get('storeName', f'Store {store_id}')
        else:
            store_id = 'STORE001'
            store_name = 'Default Store'

        cursor.execute("SELECT Store_Key FROM Dim_Store WHERE Store_ID = ?", (store_id,))
        result = cursor.fetchone()
        if result:
            return result[0]

        cursor.execute("""
            INSERT INTO Dim_Store (Store_ID, Store_Name, Store_Location)
            VALUES (?, ?, ?)
        """, (store_id, store_name, 'Location'))

        cursor.execute("SELECT @@IDENTITY")
        return cursor.fetchone()[0]

    def run_hybrid_join(self):
        """Main HYBRIDJOIN algorithm execution"""
        print("Starting HYBRIDJOIN algorithm...")
        processed = 0
        
        while self.running or self.stream_buffer or self.hash_table:
            loaded = self.load_stream_tuples()
            
            if loaded == 0 and not self.hash_table:
                if not self.running:
                    break
                time.sleep(0.1)
                continue
            
            if not self.queue_head:
                time.sleep(0.1)
                continue
            
            oldest_key = self.queue_head.key
            self.disk_buffer = self.get_disk_partition(oldest_key)
            
            for master_tuple in self.disk_buffer:
                master_key = master_tuple.get('Customer_ID', '')
                
                if master_key in self.hash_table:
                    entries = self.hash_table[master_key][:]
                    for stream_tuple, node in entries:
                        self.enrich_and_load(stream_tuple, master_tuple)
                        processed += 1
                        self.hash_table[master_key].remove((stream_tuple, node))
                        if not self.hash_table[master_key]:
                            del self.hash_table[master_key]
                        self.remove_from_queue(node)
                        self.w += 1
            
            if processed % 100 == 0 and processed > 0:
                print(f"Processed {processed} transactions...")
        
        print(f"HYBRIDJOIN completed. Total processed: {processed}")
    
    def close(self):
        """Close database connection"""
        if self.conn:
            self.conn.close()

def main():
    print("=== Walmart Data Warehouse - HYBRIDJOIN ETL ===\n")
    print("SQL Server Version\n")
    
    server = input("Server (e.g., localhost or SERVER\\INSTANCE): ") or 'localhost'
    database = input("Database name: ")
    
    print("\nAuthentication Method:")
    print("1. Windows Authentication (Trusted Connection)")
    print("2. SQL Server Authentication")
    auth_choice = input("Choose (1 or 2): ")
    
    if auth_choice == '1':
        connection_string = f"DRIVER={{ODBC Driver 17 for SQL Server}};SERVER={server};DATABASE={database};Trusted_Connection=yes;"
    else:
        username = input("Username: ")
        password = getpass.getpass("Password: ")
        connection_string = f"DRIVER={{ODBC Driver 17 for SQL Server}};SERVER={server};DATABASE={database};UID={username};PWD={password}"
    
    hj = HybridJoin(connection_string)
    if not hj.connect_db():
        print("\nPlease check your connection details and try again.")
        return
    
    if not hj.load_master_data('data/customer_master_data.csv', 'data/product_master_data.csv'):
        print("\nFailed to load master data. Please check CSV files.")
        hj.close()
        return
    
    stream_thread = threading.Thread(target=hj.stream_reader_thread, args=('data/transactional_data.csv',))
    stream_thread.start()
    
    print("\nInitializing stream buffer...")
    time.sleep(2)
    
    try:
        hj.run_hybrid_join()
    except KeyboardInterrupt:
        print("\nStopping HYBRIDJOIN...")
        hj.running = False
    except Exception as e:
        print(f"\nError during HYBRIDJOIN execution: {e}")
        hj.running = False
    
    stream_thread.join()
    hj.close()
    
    print("\nETL process completed successfully!")

if __name__ == "__main__":
    main()
